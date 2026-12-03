# frozen_string_literal: true

# Reads who an app message is for, the same way for the count and the send. A
# group is limited to the staff member's selected campaign; candidates picked by
# hand are not (a message can be sent from a candidate's own page).
module AppAnnouncementAudience
  extend ActiveSupport::Concern

  AUDIENCE_PARAMS = [:country_code, :workflow_stage_code, { candidate_ids: [] }].freeze
  AUDIENCE_KEYS = %i[country_code workflow_stage_code candidate_ids].freeze

  private

  def audience(values)
    chosen = values.to_h.symbolize_keys.slice(*AUDIENCE_KEYS)
    ensure_not_too_many!(chosen[:candidate_ids])
    scope = policy_scope(::Candidate, policy_scope_class: ::Admin::CandidatePolicy::Scope)
    scope = campaign_selection.apply(scope) if chosen[:candidate_ids].nil?

    ::Admin::AppAnnouncements::AudienceQuery.new(scope:, **chosen)
  end

  def ensure_not_too_many!(candidate_ids)
    limit = ::Admin::AppAnnouncements::AudienceQuery::MAX_CHOSEN
    return if Array(candidate_ids).size <= limit

    raise ValidationError.new(message: I18n.t('api.errors.app_announcement_too_many', count: limit))
  end
end
