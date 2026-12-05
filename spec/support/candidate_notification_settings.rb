# frozen_string_literal: true

# Most automatic notifications are off until a developer switches them on; specs
# about when they fire switch on the ones they need (every one if none named).
module CandidateNotificationSettingHelpers
  def switch_on_notifications!(*codes)
    (codes.presence || CandidateNotifications::Catalog::CODES).each do |code|
      CandidateNotificationSetting.row_for(code).update!(in_app_enabled: true, push_enabled: true)
    end
  end
end

RSpec.configure { |config| config.include CandidateNotificationSettingHelpers }
