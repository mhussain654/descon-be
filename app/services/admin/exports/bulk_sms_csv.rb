# frozen_string_literal: true

module Admin
  module Exports
    # The bulk SMS page's candidate list as CSV, for the chosen message. The
    # mobile number stays masked, as on the page.
    class BulkSmsCsv < ListCsv
      COLUMNS = %i[name file_number mobile_number sms_state last_sms_created_at last_sms_status
                   last_sms_sent_at].freeze

      def initialize(scope:, message_code:)
        super(scope:)
        @message_code = message_code
      end

      private

      def rows_for(ids)
        candidates = ::Candidate.where(id: ids).includes(:candidate_assignments)
        ::Admin::BulkSms::CandidateRowsSerializer.new(in_order_of(candidates, ids), message_code: @message_code).as_json
      end

      def cells(row)
        last_sms = row[:last_sms] || {}
        row.values_at(:full_name, :registration_number, :mobile_number_masked) + [
          label(:sms_state, row[:sms_state]),
          local_time(last_sms[:created_at]),
          label(:sms_status, last_sms[:status]),
          local_time(last_sms[:sent_at])
        ]
      end
    end
  end
end
