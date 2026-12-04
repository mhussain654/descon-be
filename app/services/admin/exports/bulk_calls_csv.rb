# frozen_string_literal: true

module Admin
  module Exports
    # The bulk call page's candidate list as CSV, for the chosen call type. The
    # mobile number stays masked, as on the page.
    class BulkCallsCsv < ListCsv
      COLUMNS = %i[name file_number mobile_number call_state last_called_at last_call_status last_call_outcome].freeze

      def initialize(scope:, voice:)
        super(scope:)
        @voice = voice
      end

      private

      def rows_for(ids)
        candidates = ::Candidate.where(id: ids).includes(:candidate_assignments)
        ::Admin::BulkCalls::CandidateRowsSerializer.new(in_order_of(candidates, ids), voice: @voice).as_json
      end

      def cells(row)
        last_call = row[:last_call] || {}
        row.values_at(:full_name, :registration_number, :mobile_number_masked) + [
          label(:call_state, row[:call_state]),
          local_time(last_call[:called_at]),
          label(:call_status, last_call[:status]),
          label(:call_outcome, last_call[:outcome])
        ]
      end
    end
  end
end
