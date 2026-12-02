# frozen_string_literal: true

module Admin
  module SmsContacts
    # One contact with its groups and, for a chosen message, whether it was
    # already sent (`sms_state`: not_sent, queued or sent). The CNIC and passport
    # number are masked: the page only needs to show that they were given.
    class ContactSerializer
      def initialize(contact, groups:, sms_state: nil)
        @contact = contact
        @groups = groups
        @sms_state = sms_state
      end

      def as_json(*)
        {
          id: @contact.public_id, mobile_number: @contact.mobile_number, full_name: @contact.full_name,
          cnic: @contact.cnic && ::Candidates::CnicMasker.call(@contact.cnic), passport_number: masked_passport,
          campaign_name: @contact.campaign_name, groups: serialized_groups, sms_state: @sms_state
        }
      end

      private

      def serialized_groups = @groups.map { |group| { id: group.public_id, name: group.name } }

      def masked_passport
        number = @contact.passport_number
        return if number.blank?

        number.length > 3 ? "#{'*' * (number.length - 3)}#{number[-3..]}" : number
      end
    end
  end
end
