# frozen_string_literal: true

module Admin
  module CandidateBankDetails
    # The first step of two-step approval for bank details, as
    # DocumentReviews::CheckService is for a document: a staff member compared
    # them with the proof and marks them ready. They stay submitted -- the
    # candidate is told nothing and may still change them, which starts over --
    # until an approver decides (DecisionService).
    class CheckService < ApplicationService
      def initialize(actor:, candidate:, request_id:)
        @actor = actor
        @candidate = candidate
        @request_id = request_id
      end

      def call
        CandidateBankDetail.transaction do
          bank_detail = lock_unchecked_bank_detail!
          bank_detail.update!(checked_at: Time.current, checked_by: @actor)
          create_audit_event!(bank_detail)
          bank_detail
        end
      end

      private

      def lock_unchecked_bank_detail!
        assignment = @candidate.current_assignment
        bank_detail = assignment && CandidateBankDetail.current_version.lock.find_by(candidate_assignment: assignment)
        raise CandidateBankDetailNotFoundError if bank_detail.blank?
        raise DocumentAlreadyReviewedError unless bank_detail.status_code == 'submitted'
        raise DocumentAlreadyCheckedError if bank_detail.checked_at

        bank_detail
      end

      def create_audit_event!(bank_detail)
        AuditEvent.create!(
          actor: @actor, candidate: @candidate, candidate_assignment: bank_detail.candidate_assignment,
          entity_type: 'CandidateBankDetail', entity_id: bank_detail.id, action_code: 'candidate_bank_detail_checked',
          request_id: @request_id, occurred_at: bank_detail.checked_at,
          metadata: { actor_public_id: @actor.public_id, candidate_public_id: @candidate.public_id,
                      bank_detail_public_id: bank_detail.public_id }
        )
      end
    end
  end
end
