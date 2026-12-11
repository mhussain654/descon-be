# frozen_string_literal: true

module Admin
  module DocumentDownloads
    # How many files, and how many bytes, each assignment's ZIP folder would
    # hold -- all documents and verified only -- so the page can show the size
    # and time before anything is built. The list's totals also count the
    # candidates with at least one file in each set: only they go in a ZIP.
    # `document_type_codes`, when given, counts only those document types.
    class SizeSummary
      EMPTY = { all: { file_count: 0, byte_size: 0 }, verified: { file_count: 0, byte_size: 0 } }.freeze

      # assignment_ids: ids, or a subquery selecting them.
      def self.by_assignment(assignment_ids, document_type_codes: [])
        rows(assignment_ids, document_type_codes)
          .group('candidate_documents.candidate_assignment_id')
          .pluck('candidate_documents.candidate_assignment_id', *columns)
          .to_h { |id, *values| [id, totals(values)] }
      end

      def self.total(assignment_ids, document_type_codes: [])
        *values, all_candidates, verified_candidates =
          rows(assignment_ids, document_type_codes).pick(*columns, *candidate_columns)
        sums = totals(values)
        { all: sums[:all].merge(candidate_count: all_candidates.to_i),
          verified: sums[:verified].merge(candidate_count: verified_candidates.to_i) }
      end

      # The assignments with at least one file in the set: the candidates a ZIP of it holds.
      def self.assignments_with_files(document_set, document_type_codes: [])
        DocumentScope.call(document_set, document_type_codes).joins(:files).select(:candidate_assignment_id)
      end

      def self.rows(assignment_ids, document_type_codes)
        DocumentScope.call('all', document_type_codes).joins(:files).where(candidate_assignment_id: assignment_ids)
      end

      def self.columns
        verified = "candidate_documents.status_code = 'verified'"
        [
          Arel.sql('COUNT(candidate_document_files.id)'),
          Arel.sql('COALESCE(SUM(candidate_document_files.byte_size), 0)'),
          Arel.sql("COUNT(candidate_document_files.id) FILTER (WHERE #{verified})"),
          Arel.sql("COALESCE(SUM(candidate_document_files.byte_size) FILTER (WHERE #{verified}), 0)")
        ]
      end

      def self.candidate_columns
        [
          Arel.sql('COUNT(DISTINCT candidate_documents.candidate_assignment_id)'),
          Arel.sql('COUNT(DISTINCT candidate_documents.candidate_assignment_id) ' \
                   "FILTER (WHERE candidate_documents.status_code = 'verified')")
        ]
      end

      def self.totals(values)
        all_files, all_bytes, verified_files, verified_bytes = values.map(&:to_i)
        { all: { file_count: all_files, byte_size: all_bytes },
          verified: { file_count: verified_files, byte_size: verified_bytes } }
      end

      private_class_method :rows, :columns, :candidate_columns, :totals
    end
  end
end
