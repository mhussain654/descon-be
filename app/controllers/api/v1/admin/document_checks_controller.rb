# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Marks a submitted document ready for approval, the first step of
      # two-step approval (Admin::DocumentReviews::CheckService).
      class DocumentChecksController < ProtectedStaffController
        include IdempotentRequestHandling

        rescue_from Pundit::NotAuthorizedError, with: :render_review_not_allowed

        def create
          authorize candidate_document, :check?, policy_class: ::Admin::CandidateDocumentPolicy

          render_idempotent_response(scope: 'admin.candidate_documents.checks.create', subject: current_user,
                                     fingerprint:, required: true) do
            success_payload(data: serialized_result, status: :created)
          end
        end

        private

        def candidate_document
          @candidate_document ||=
            data_scope.assignment_records(CandidateDocument.current_version.joins(:submission_item))
                      .find_by(public_id: params.expect(:candidate_document_id)) ||
            raise(CandidateDocumentNotFoundError)
        end

        def dates = params.permit(:issued_on, :expires_on).to_h.symbolize_keys

        def fingerprint
          ::Admin::DocumentReviews::DecisionFingerprint.call(action: 'checked', document: candidate_document, request:,
                                                             issued_on: dates[:issued_on],
                                                             expires_on: dates[:expires_on])
        end

        def serialized_result
          result = ::Admin::DocumentReviews::CheckService.call(
            actor: current_user, document: candidate_document, request_id: request.request_id, **dates
          )
          ::Admin::DocumentReviewDecisionSerializer.new(result).as_json
        end

        def render_review_not_allowed
          render_api_error(ReviewNotAllowedError.new)
        end
      end
    end
  end
end
