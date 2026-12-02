# frozen_string_literal: true

module Admin
  module SmsContacts
    # One uploaded contact file: its group, row counts and who uploaded it.
    class ImportSerializer
      def initialize(import)
        @import = import
      end

      def as_json(*)
        {
          id: @import.public_id, source_filename: @import.source_filename,
          group: { id: @import.sms_contact_group&.public_id, name: @import.group_name },
          total_rows: @import.total_rows, valid_rows: @import.valid_rows, invalid_rows: @import.invalid_rows,
          new_contacts: @import.new_contacts, created_by: ::Users::ActorReference.call(@import.created_by),
          created_at: @import.created_at.utc.iso8601
        }
      end
    end
  end
end
