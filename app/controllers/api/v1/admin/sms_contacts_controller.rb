# frozen_string_literal: true

module Api
  module V1
    module Admin
      # The Contact SMS contact book (developers only): contacts in any chosen
      # groups and matching a search or campaign, with -- for a chosen message --
      # who was already sent it (`index`, SmsContacts::AudienceQuery), adding,
      # changing and removing one contact, and the messages contacts can be sent
      # (`templates`).
      class SmsContactsController < ProtectedStaffController
        include AdminContactSmsHandling

        CONTACT_PARAMS = [:mobile_number, :full_name, :cnic, :passport_number, :campaign_name,
                          { group_ids: [] }].freeze

        def index
          authorize_contact_sms
          query = audience_query
          contacts, pagination = paginated(query.call)
          render_collection(data: serialized(contacts, query), pagination:, meta: index_meta(query))
        end

        def create
          authorize_contact_sms
          render_success(data: serialized_one(save_contact!), status: :created)
        end

        def update
          authorize_contact_sms
          render_success(data: serialized_one(save_contact!(contact)))
        end

        def destroy
          authorize_contact_sms
          ::SmsContacts::RemoveContact.call(actor: current_user, contact:, request_id: request.request_id)
          head :no_content
        end

        def templates
          authorize_contact_sms
          render_success(data: ::SmsContacts::StartBatch.sendable_templates.map do |template|
            ::Admin::BulkSms::TemplateSerializer.new(template).as_json
          end)
        end

        private

        def contact = contact_sms_scope(::SmsContact).find_by!(public_id: params.expect(:id))

        def save_contact!(existing = nil)
          attributes = params.expect(sms_contact: CONTACT_PARAMS).to_h.symbolize_keys
          ::SmsContacts::SaveContact.call(actor: current_user, contact: existing, attributes:,
                                          request_id: request.request_id)
        end

        def serialized_one(record)
          ::Admin::SmsContacts::ContactSerializer.new(record, groups: record.groups.order(:name).to_a).as_json
        end

        def audience_query
          code = params[:message_code].presence
          template = code && ::SmsContacts::StartBatch.template_for!(code)
          query = ::SmsContacts::AudienceQuery.new(params:, template:, scope: contact_sms_scope(::SmsContact))
          query.sent_mode
          query
        end

        def serialized(contacts, query)
          ids = contacts.map(&:id)
          groups = ::SmsContactGroupMembership.where(sms_contact_id: ids).includes(:sms_contact_group)
                                              .group_by(&:sms_contact_id)
          states = query.sms_states(ids)
          contacts.map do |contact|
            ::Admin::SmsContacts::ContactSerializer.new(
              contact, groups: groups.fetch(contact.id, []).map(&:sms_contact_group).sort_by(&:name),
                       sms_state: query.message_code && states.fetch(contact.id, 'not_sent')
            ).as_json
          end
        end

        def index_meta(query)
          { summary: query.summary, campaigns: ::SmsContact.where.not(campaign_name: nil).distinct.order(:campaign_name)
                                                           .pluck(:campaign_name),
            batch_limit: ::CandidateSms::StartBulkBatch::MAX_BATCH_SIZE,
            per_minute: ::CandidateSms::StartBulkBatch::PER_MINUTE }
        end
      end
    end
  end
end
