# frozen_string_literal: true

# One phone a candidate is signed in on that push notifications go to
# (PushNotifications::DeliveryService). A phone has one entry: registering its
# token again moves it to the session that registered it.
class CandidatePushDevice < ApplicationRecord
  PLATFORMS = %w[android ios].freeze

  belongs_to :candidate_session

  validates :token, presence: true, uniqueness: true, length: { maximum: 4096 }
  validates :platform, inclusion: { in: PLATFORMS }

  # The candidate's phones whose app session is still signed in: not signed out, and not expired.
  def self.reachable_for(candidate)
    joins(:candidate_session).merge(CandidateSession.signed_in.where(candidate_id: candidate.id))
  end
end
