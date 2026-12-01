# frozen_string_literal: true

FactoryBot.define do
  factory :bulk_sms_batch do
    created_by factory: %i[user]
    message_code { 'registered' }
    requested_limit { 10 }
    selected_count { 1 }
    send_interval_seconds { 3 }
    sends_until { Time.current }
  end
end
