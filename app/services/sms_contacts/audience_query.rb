# frozen_string_literal: true

module SmsContacts
  # Who a Contact SMS goes to, chosen the ways a developer picks people:
  #
  # - `group_ids`: anyone in any of these groups (none chosen = the whole book);
  # - `search`: part of a name or mobile number (0300..., 300..., +92300... all match);
  # - `campaign`: the campaign the uploads gave;
  # - with a message (`message_code`): `sent` -- `not_sent` (default), `sent`
  #   (pending or sent) or `all`.
  #
  # `call` is the page of contacts to show; `due` is who a batch can send the
  # message to now -- matching, not already sent it, with a name when the
  # message uses one, and (`contact_ids`) only the contacts ticked, if any.
  class AudienceQuery
    SENT_MODES = %w[not_sent sent all].freeze

    attr_reader :message_code

    def initialize(params:, template: nil, scope: SmsContact.all)
      @params = params
      @scope = scope
      @template = template
      @message_code = template&.message_code
    end

    def call = shown.order(:full_name, :mobile_number)

    def due
      scope = matching.where.not(id: already_sent.select(:sms_contact_id))
      scope = scope.where.not(full_name: [nil, '']) if needs_name?
      scope = scope.where(public_id: contact_ids) if contact_ids.any?
      scope.order(:id)
    end

    # { matching:, sent:, remaining:, missing_name: } -- the last three only with a message.
    def summary
      return { matching: matching.count } unless @template

      { matching: matching.count, sent: matching.where(id: already_sent.select(:sms_contact_id)).count,
        remaining: due.count, missing_name: needs_name? ? missing_name_count : 0 }
    end

    # What a batch records about how its contacts were chosen.
    def recorded_filters
      { 'group_ids' => groups.map(&:public_id), 'search' => search, 'campaign' => campaign,
        'picked' => contact_ids.size }.compact_blank
    end

    def groups
      @groups ||= SmsContactGroup.where(public_id: list_param(:group_ids)).to_a
    end

    def sent_mode
      mode = @params[:sent].to_s.presence || 'not_sent'
      raise InvalidQueryParameterError.new(field: 'sent') unless SENT_MODES.include?(mode)

      mode
    end

    # { contact_id => 'queued' | 'sent' } for these contacts and the chosen message.
    def sms_states(contact_ids)
      return {} unless @template

      SmsContactDelivery.where(sms_contact_id: contact_ids, message_code: @message_code, status: %w[pending sent])
                        .pluck(:sms_contact_id, :status)
                        .each_with_object({}) do |(id, status), states|
                          states[id] = 'sent' if status == 'sent'
                          states[id] ||= 'queued'
                        end
    end

    private

    def shown
      return matching unless @template

      case sent_mode
      when 'sent' then matching.where(id: already_sent.select(:sms_contact_id))
      when 'not_sent' then matching.where.not(id: already_sent.select(:sms_contact_id))
      else matching
      end
    end

    def matching
      scope = @scope
      scope = scope.where(id: group_members.select(:sms_contact_id)) if group_filter?
      scope = scope.where(campaign_name: campaign) if campaign
      search ? search_scope(scope) : scope
    end

    def group_filter? = list_param(:group_ids).any?

    def group_members = SmsContactGroupMembership.where(sms_contact_group_id: groups.map(&:id))

    def search_scope(scope)
      pattern = "%#{ActiveRecord::Base.sanitize_sql_like(search)}%"
      digits = search.gsub(/\D/, '').sub(/\A(92|0)/, '')
      condition = scope.where('sms_contacts.full_name ILIKE ?', pattern)
      digits.length >= 3 ? condition.or(scope.where('sms_contacts.mobile_number LIKE ?', "%#{digits}%")) : condition
    end

    # Without removed contacts' SMS: one empty id would make `NOT IN` match nobody.
    def already_sent
      SmsContactDelivery.where(message_code: @message_code, status: %w[pending sent]).where.not(sms_contact_id: nil)
    end

    def needs_name? = @template&.variables&.include?('name')

    def missing_name_count
      matching.where(full_name: [nil, '']).where.not(id: already_sent.select(:sms_contact_id)).count
    end

    def search = @params[:search].to_s.squish.presence
    def campaign = @params[:campaign].to_s.squish.presence
    def contact_ids = @contact_ids ||= list_param(:contact_ids)

    def list_param(name)
      Array(@params[name]).flat_map { |value| value.to_s.split(',') }.map(&:strip).compact_blank
    end
  end
end
