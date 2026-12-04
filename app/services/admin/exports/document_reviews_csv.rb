# frozen_string_literal: true

module Admin
  module Exports
    # The document review queue as CSV, from the same row data the page shows.
    class DocumentReviewsCsv < ListCsv
      COLUMNS = %i[name file_number country project craft submitted_at review_state documents_verified
                   documents_rejected documents_pending documents_required].freeze

      private

      def rows_for(ids)
        submissions = ::CandidateDocumentSubmission.where(id: ids)
                                                   .preload(*::Admin::DocumentReviewQueueQuery::PRELOADS)
        in_order_of(submissions, ids).map do |submission|
          ::Admin::DocumentReviewQueueItemSerializer.new(submission).as_json
        end
      end

      def cells(row)
        assignment = row[:assignment]
        [row.dig(:candidate, :full_name), assignment[:registration_number]] +
          %i[country project craft].map { |name| assignment.dig(name, :name) } +
          [local_time(row[:submitted_at])] + review_cells(row[:review])
      end

      def review_cells(review)
        [label(:review_state, review[:review_state])] +
          review.values_at(:verified, :rejected, :pending_review, :required_total)
      end
    end
  end
end
