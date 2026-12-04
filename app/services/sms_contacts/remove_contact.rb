# frozen_string_literal: true

module SmsContacts
  # Removes one contact from the book and all its groups. An SMS still waiting to
  # go to it is not sent; what was already sent stays in its batch's counts,
  # linked to no contact, as do the upload reports. Audited.
  class RemoveContact < ApplicationService
    def initialize(actor:, contact:, request_id: nil)
      @actor = actor
      @contact = contact
      @request_id = request_id
    end

    def call
      SmsContact.transaction do
        skip_waiting_sms!
        @contact.groups.each(&:touch)
        @contact.destroy!
        audit!
      end
    end

    private

    def skip_waiting_sms!
      @contact.deliveries.where(status: 'pending')
              .update_all(status: 'skipped', error_code: 'contact_removed', updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    end

    def audit!
      AuditEvent.create!(
        actor: @actor, entity_type: 'SmsContact', entity_id: @contact.id, action_code: 'sms_contact_removed',
        request_id: @request_id, occurred_at: Time.current,
        metadata: { sms_contact_public_id: @contact.public_id }
      )
    end
  end
end
