# frozen_string_literal: true

module Admin
  # One automatic notification for the admin page: when it is sent (in the
  # staff member's language), its two switches and the wording in force.
  class CandidateNotificationSettingSerializer
    def initialize(setting)
      @setting = setting
    end

    def as_json(*)
      code = @setting.message_code
      group = CandidateNotifications::Catalog.group_of(code)
      {
        message_code: code, label: I18n.t("candidate_notification_settings.events.#{code}"),
        group:, group_label: I18n.t("candidate_notification_settings.groups.#{group}"),
        in_app_enabled: @setting.in_app_enabled, push_enabled: @setting.push_enabled,
        placeholders:, reworded: @setting.reworded?,
        title: wording('title'), body: wording('body'),
        # Only a body naming a value needs wording for when the value is unknown.
        plain_body: placeholders.any? ? wording('plain_body') : nil
      }
    end

    private

    def placeholders
      @placeholders ||= CandidateNotificationSetting.placeholders(@setting.message_code)
    end

    def wording(part)
      CandidateNotificationSetting::LOCALES.index_with { |locale| @setting.wording(part, locale) }
    end
  end
end
