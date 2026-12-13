# frozen_string_literal: true

module Admin
  module DocumentReviews
    # The first step of two-step approval: a staff member has looked at a
    # submitted document, entered its dates and marks it ready for approval. It
    # stays under review -- the candidate is told nothing and their stage does
    # not move -- until an approver decides (DecisionService).
    #
    # Also for a document the system rejected as not looking like an ID
    # (Candidates::Documents::AutomaticRejectionService) when staff disagree: it
    # goes back under review, marked ready.
    class CheckService < ApplicationService
      def initialize(actor:, document:, request_id:, issued_on: nil, expires_on: nil)
        @actor = actor
        @document = document
        @request_id = request_id
        @dates = { issued_on: issued_on.presence, expires_on: expires_on.presence }.compact
      end

      def call
        CandidateDocument.transaction do
          document = lock_document!
          @overrode_automatic_rejection = document.rejected_automatically?
          document.update!(under_review_attributes.merge(@dates, checked_at: Time.current, checked_by: @actor))
          create_audit_event!(document)
          submission = document.candidate_document_submission
          DecisionResult.new(document:, submission:, summary: SubmissionSummaryBuilder.call(submission:))
        end
      end

      private

      def lock_document!
        document = CandidateDocument.current_version.joins(:submission_item).lock.find_by(id: @document.id)
        raise CandidateDocumentNotFoundError if document.blank?
        return document if document.rejected_automatically?
        raise DocumentAlreadyReviewedError if %w[verified rejected].include?(document.status_code)
        raise DocumentNotPendingReviewError unless document.status_code == 'under_verification'
        raise DocumentAlreadyCheckedError if document.checked_at

        document
      end

      def under_review_attributes
        { status_code: 'under_verification', rejected_automatically: false, rejection_reason: nil, verified_at: nil }
      end

      def create_audit_event!(document)
        assignment = document.candidate_assignment
        AuditEvent.create!(
          actor: @actor, candidate: assignment.candidate, candidate_assignment: assignment,
          entity_type: 'CandidateDocument', entity_id: document.id, action_code: 'candidate_document_checked',
          request_id: @request_id, metadata: audit_metadata(document), occurred_at: document.checked_at
        )
      end

      def audit_metadata(document)
        {
          actor_public_id: @actor.public_id, document_public_id: document.public_id,
          requirement_code: document.submission_item.requirement_code
        }.merge(@overrode_automatic_rejection ? { overrode_automatic_rejection: true } : {})
      end
    end
  end
end
