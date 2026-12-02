# frozen_string_literal: true

module Admin
  module SmsContacts
    # One row of an upload's report: the number as saved (or as the file had it, when invalid) and why it was left out.
    class ImportRowSerializer
      def initialize(row)
        @row = row
      end

      def as_json(*)
        { row_number: @row.row_number, mobile_number: @row.mobile_number, full_name: @row.full_name,
          status: @row.status, error_code: @row.error_code }
      end
    end
  end
end
