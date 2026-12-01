# frozen_string_literal: true

# An SMS with `message_code` already recorded for the assignment, as the bulk SMS specs need.
module BulkSmsHelpers
  def sms_for(assignment, message_code, status: 'sent', **attributes)
    CandidateSmsDelivery.create!(candidate: assignment.candidate, candidate_assignment: assignment, message_code:,
                                 locale: 'en', status:, dedupe_key: "spec:#{SecureRandom.uuid}", **attributes)
  end
end

RSpec.configure { |config| config.include BulkSmsHelpers }
