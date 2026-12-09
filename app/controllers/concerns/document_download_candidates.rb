# frozen_string_literal: true

# The Download documents page's candidate list, the same for showing it and for
# a ZIP of everyone it matches: the staff member's visible candidates in their
# working campaign (Admin::DocumentDownloads::CandidateQuery).
module DocumentDownloadCandidates
  extend ActiveSupport::Concern

  private

  def document_download_candidates(values)
    scope = policy_scope(::Candidate, policy_scope_class: ::Admin::CandidatePolicy::Scope)
    ::Admin::DocumentDownloads::CandidateQuery.new(scope: campaign_selection.apply(scope), params: values)
  end

  def page_param(name)
    value = params.dig(:page, name)
    return if value.blank?

    number = Integer(value, exception: false)
    number&.positive? ? number : raise(InvalidQueryParameterError.new(field: "page.#{name}"))
  end

  def pagination(page, size, total)
    { page:, per_page: size, total_count: total, total_pages: (total.to_f / size).ceil }
  end
end
