# frozen_string_literal: true

module Admin
  module DocumentReviews
    # Counts what a submission still needs reviewed: each required document, plus
    # the candidate's current bank details as one more item, reviewed on the same
    # page. Bank details awaiting review count
    # as pending, so a candidate is only "verified" once they are verified too.
    class SubmissionSummaryBuilder < ApplicationService
      # Bank detail status -> the matching document review status.
      BANK_DETAIL_STATUSES = { 'submitted' => 'under_verification', 'verified' => 'verified',
                               'rejected' => 'rejected' }.freeze

      def initialize(submission:)
        @submission = submission
      end

      def call
        ReviewSummary.new(
          checked: [*required_documents, bank_detail].compact.count(&:awaiting_approval?),
          pending_review: count('under_verification'),
          rejected: count('rejected'),
          required_total: statuses.size,
          review_state: review_state,
          verified: count('verified')
        )
      end

      private

      def count(status) = statuses.count(status)

      def required_documents
        @required_documents ||= submission_items.select(&:required).map(&:candidate_document)
      end

      # A list preloads these; a single decision does not.
      def submission_items
        items = @submission.submission_items
        items.loaded? ? items : items.includes(:candidate_document)
      end

      def bank_detail = @submission.candidate_assignment.current_bank_detail

      # One review status per item: the required documents, then the bank details when the candidate has any.
      def statuses
        @statuses ||= begin
          document_statuses = required_documents.map(&:status_code)
          bank_detail ? document_statuses + [BANK_DETAIL_STATUSES.fetch(bank_detail.status_code)] : document_statuses
        end
      end

      def review_state
        ReviewStateResolver.call(
          pending_review: count('under_verification'),
          rejected: count('rejected'),
          required_total: statuses.size,
          verified: count('verified')
        )
      end
    end
  end
end
