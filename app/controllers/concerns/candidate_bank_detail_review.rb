# frozen_string_literal: true

# Shared by the bank detail check, verification and rejection endpoints:
# authorizes the reviewer, runs the decision idempotently and renders the
# updated details.
module CandidateBankDetailReview
  extend ActiveSupport::Concern

  include IdempotentRequestHandling

  DECISION_QUERIES = { 'verified' => :verify?, 'rejected' => :reject? }.freeze

  private

  def review!(decision:, scope:, rejection_reason: nil)
    authorize CandidateBankDetail, DECISION_QUERIES.fetch(decision), policy_class: ::Admin::CandidateBankDetailPolicy

    render_idempotent_review(scope:) do
      ::Admin::CandidateBankDetails::DecisionService.call(
        actor: current_user, candidate: review_candidate, decision:, rejection_reason:, request_id: request.request_id
      )
    end
  end

  # The block changes the bank details and returns them.
  def render_idempotent_review(scope:)
    render_idempotent_response(scope:, subject: current_user, required: true) do
      success_payload(data: ::Admin::CandidateBankDetailSerializer.new(yield).as_json, status: :created)
    end
  end

  def review_candidate
    data_scope.candidates(::Candidate).find_by!(public_id: params.expect(:candidate_id))
  end
end
