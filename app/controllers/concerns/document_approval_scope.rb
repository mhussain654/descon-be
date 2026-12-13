# frozen_string_literal: true

# The candidates an approver's Ready for approval list draws from: those they
# may see, in their working campaign.
module DocumentApprovalScope
  extend ActiveSupport::Concern

  private

  def candidate_scope
    campaign_selection.apply(policy_scope(::Candidate, policy_scope_class: ::Admin::CandidateWorkflowPolicy::Scope))
  end

  # `search` and `filter`, from a query string or a request body.
  def ready_query(source)
    filters = source[:filter].respond_to?(:permit) ? source[:filter].permit(:country_code, :craft_code).to_h : {}
    ::Admin::DocumentApprovals::ReadyQuery.new(scope: candidate_scope, search: source[:search], filters:)
  end
end
