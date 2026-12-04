# frozen_string_literal: true

module SmsContacts
  # Adds one contact by hand, or changes one, like editing a phone's contacts.
  # The mobile number is required and only one contact has it. The other values
  # are optional and tidied as an upload's are (RowChecker); a blank one clears
  # what was saved, and one left out stays. `group_ids` replaces the contact's
  # groups. Audited with the names of what changed, never the values.
  class SaveContact < ApplicationService
    PROFILE_KEYS = %i[full_name cnic passport_number campaign_name].freeze

    def initialize(actor:, attributes:, contact: nil, request_id: nil)
      @actor = actor
      @attributes = attributes
      @contact = contact || SmsContact.new(created_by: actor)
      @request_id = request_id
    end

    def call
      SmsContact.transaction do
        adding = @contact.new_record?
        changed = save_values!
        changed << 'groups' if @attributes.key?(:group_ids) && groups_replaced?
        audit!(adding ? 'sms_contact_created' : 'sms_contact_updated', changed) if adding || changed.any?
        @contact
      end
    rescue ActiveRecord::RecordNotUnique
      raise number_error('number_taken')
    end

    private

    def save_values!
      @contact.assign_attributes(profile_values)
      assign_number! if @contact.new_record? || @attributes.key?(:mobile_number)
      changed = @contact.changed - %w[public_id created_by_id]
      @contact.save!
      changed
    end

    def profile_values
      RowChecker.profile(@attributes.stringify_keys).slice(*(PROFILE_KEYS & @attributes.keys))
    end

    def assign_number!
      raw = @attributes[:mobile_number].to_s.strip
      raise number_error('number_missing') if raw.empty?

      @contact.mobile_number = free_number(PhoneNumbers::Normalizer.call(raw))
    end

    def free_number(number)
      raise number_error('number_invalid') unless SmsContact::MOBILE_NUMBER_FORMAT.match?(number)
      raise number_error('number_taken') if SmsContact.where(mobile_number: number).where.not(id: @contact.id).exists?

      number
    end

    # True when the contact's groups changed.
    def groups_replaced?
      wanted = chosen_groups
      current = @contact.memberships.includes(:sms_contact_group).map(&:sms_contact_group)
      changed = (current | wanted) - (current & wanted)
      move!(adding: wanted - current, leaving: current - wanted) if changed.any?
      changed.any?
    end

    def move!(adding:, leaving:)
      @contact.memberships.where(sms_contact_group_id: leaving.map(&:id)).delete_all
      adding.each { |group| @contact.memberships.create!(sms_contact_group: group) }
      (adding + leaving).each(&:touch)
    end

    def chosen_groups
      ids = Array(@attributes[:group_ids]).compact_blank.uniq
      groups = SmsContactGroup.where(public_id: ids).to_a
      return groups if groups.size == ids.size

      raise ValidationError.new(field: 'sms_contact.group_ids',
                                message: I18n.t('api.sms_contacts.errors.group_not_found'))
    end

    def number_error(key)
      ValidationError.new(field: 'sms_contact.mobile_number', message: I18n.t("api.sms_contacts.errors.#{key}"))
    end

    def audit!(action_code, changed)
      AuditEvent.create!(
        actor: @actor, entity_type: 'SmsContact', entity_id: @contact.id, action_code:, request_id: @request_id,
        occurred_at: Time.current,
        metadata: { sms_contact_public_id: @contact.public_id, changed_fields: changed.sort }
      )
    end
  end
end
