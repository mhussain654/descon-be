# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Downloads the document review queue as CSV, with the page's filters,
      # sort and working campaign.
      class DocumentSubmissionExportsController < ProtectedStaffController
        include CsvDownload

        rescue_from Pundit::NotAuthorizedError, with: :render_review_not_allowed

        def show
          authorize CandidateDocumentSubmission, :index?, policy_class: ::Admin::DocumentSubmissionPolicy

          scope = policy_scope(CandidateDocumentSubmission,
                               policy_scope_class: ::Admin::DocumentSubmissionPolicy::Scope)
          query = ::Admin::DocumentReviewQueueQuery.new(
            scope: campaign_selection.apply_to_assignment_records(scope), params:
          )
          export = ::Admin::Exports::DocumentReviewsCsv.call(scope: query.sorted_scope)
          send_audited_csv(export, name: 'document-reviews', action_code: 'document_reviews_exported',
                                   applied_filters: query.applied_filters)
        end

        private

        def render_review_not_allowed
          render_api_error(ReviewNotAllowedError.new)
        end
      end
    end
  end
end
