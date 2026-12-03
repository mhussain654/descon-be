# frozen_string_literal: true

# What the candidate has been told: the SMS sent to them and their in-app notifications.
module CandidateMessageHistory
  extend ActiveSupport::Concern

  included do
    has_many :candidate_sms_deliveries, dependent: :restrict_with_exception
    has_many :candidate_notifications, dependent: :restrict_with_exception
  end
end
