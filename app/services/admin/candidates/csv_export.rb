# frozen_string_literal: true

module Admin
  module Candidates
    # The candidate list as a CSV file for staff, one row per candidate.
    class CsvExport < ::Admin::Exports::ListCsv
      COLUMNS = %i[name cnic mobile_number file_number passport_number current_stage].freeze

      private

      def headers_scope = 'api.candidate_export.headers'

      def rows_for(ids)
        in_order_of(::Candidate.where(id: ids).includes(candidate_assignments: :current_workflow_stage), ids)
      end

      def cells(candidate)
        assignment = candidate.current_assignment
        [
          candidate.full_name,
          candidate.cnic,
          local_mobile_number(candidate.mobile_number),
          assignment&.registration_number,
          candidate.passport_number,
          assignment&.current_workflow_stage&.name_for
        ]
      end
    end
  end
end
