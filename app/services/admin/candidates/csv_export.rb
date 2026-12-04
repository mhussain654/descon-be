# frozen_string_literal: true

require 'csv'

module Admin
  module Candidates
    # The candidate list as a CSV file for staff: the given (already filtered and
    # sorted) candidates, one row each. Opened mostly in Excel, so the file is
    # UTF-8 with a byte order mark (Urdu names) and mobile numbers are written
    # as 0300-1234567, which Excel keeps as text instead of turning into a number.
    class CsvExport < ApplicationService
      COLUMNS = %i[name cnic mobile_number file_number passport_number current_stage].freeze
      BYTE_ORDER_MARK = "\uFEFF"
      BATCH_SIZE = 500
      PAKISTANI_MOBILE_FORMAT = /\A\+92(3\d{2})(\d{7})\z/

      def initialize(scope:)
        super()
        @scope = scope
      end

      def call
        # Without the list's eager loading: `pluck` would turn it into a join and
        # repeat a candidate once per assignment.
        ids = @scope.except(:includes).pluck(:id)
        content = CSV.generate(row_sep: "\r\n") do |csv|
          csv << headers
          ids.each_slice(BATCH_SIZE) { |batch| append_rows(csv, batch) }
        end
        Result.new(content: BYTE_ORDER_MARK + content, candidate_count: ids.size)
      end

      Result = Data.define(:content, :candidate_count)

      private

      def headers
        COLUMNS.map { |column| I18n.t("api.candidate_export.headers.#{column}") }
      end

      # Loaded in batches so a large list is never held as records all at once,
      # and written in the order the ids were sorted in.
      def append_rows(csv, ids)
        candidates = ::Candidate.where(id: ids)
                                .includes(candidate_assignments: :current_workflow_stage)
                                .index_by(&:id)
        candidates.values_at(*ids).compact.each do |candidate|
          csv << ::Admin::Reports::FormulaInjectionGuard.sanitize_row(row(candidate))
        end
      end

      def row(candidate)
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

      def local_mobile_number(number)
        number.to_s.sub(PAKISTANI_MOBILE_FORMAT, '0\1-\2')
      end
    end
  end
end
