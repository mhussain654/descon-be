# frozen_string_literal: true

module Admin
  module DocumentDownloads
    # One candidate on the Download documents page, with the size of their
    # folder; full CNIC, as the admin dashboard masks nothing.
    class CandidateSerializer
      def initialize(candidate, sizes:)
        @candidate = candidate
        @sizes = sizes
      end

      def as_json(*)
        assignment = @candidate.current_assignment
        {
          id: @candidate.public_id, full_name: @candidate.full_name,
          cnic: ::Candidates::CnicNormalizer.call(@candidate.cnic),
          registration_number: assignment&.registration_number, status_code: @candidate.status_code,
          country: reference(assignment&.country), craft: reference(assignment&.craft),
          documents: (assignment && @sizes[assignment.id]) || SizeSummary::EMPTY
        }
      end

      private

      def reference(record) = record && { code: record.code, name: record.name_for }
    end
  end
end
