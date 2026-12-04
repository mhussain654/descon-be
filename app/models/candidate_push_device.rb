# frozen_string_literal: true

# One phone a candidate is signed in on that push notifications go to
# (PushNotifications::DeliveryService). A phone has one entry: registering its
# token again moves it to the session that registered it.
class CandidatePushDevice < ApplicationRecord
  PLATFORMS = %w[android].freeze

  belongs_to :candidate_session

  validates :token, presence: true, uniqueness: true, length: { maximum: 4096 }
  validates :platform, inclusion: { in: PLATFORMS }

  # The candidate's phones whose app session is still signed in: not signed out, and not expired.
  def self.reachable_for(candidate)
    signed_in = CandidateRefreshToken.active.select(:candidate_session_id)
    joins(:candidate_session)
      .where(candidate_sessions: { candidate_id: candidate.id, revoked_at: nil })
      .where(candidate_session_id: signed_in)
  end
end
