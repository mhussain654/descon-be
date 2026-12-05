# frozen_string_literal: true

module Api
  module V1
    module Candidate
      # The candidate's in-app notifications, newest first, with their unread count.
      # While staff have notifications switched off (`enabled: false`) the list is
      # empty. `show_bell` and `show_tab` are where the app shows them: the bell in
      # its page headers and the tab in the bottom bar, both false while switched off.
      # `meta.push_prompt` is the app's "allow notifications" pop-up
      # (PushPermissionPromptSetting).
      class NotificationsController < ProtectedController
        DEFAULT_PAGE_SIZE = 20
        MAX_PAGE_SIZE = 50

        def index
          authorize current_candidate, policy_class: ::Candidates::NotificationPolicy

          page = page_param(:number) || 1
          size = page_param(:size) || DEFAULT_PAGE_SIZE
          raise InvalidQueryParameterError.new(field: 'page.size') if size > MAX_PAGE_SIZE

          response.headers['Cache-Control'] = 'private, no-store'
          render_notifications(page, size)
        end

        private

        def render_notifications(page, size)
          setting = ::AppFeatureSetting.current
          scope = listed(setting.in_app_notifications_enabled)
          records = scope.newest_first.offset((page - 1) * size).limit(size)

          render_collection(
            data: serialized(records),
            pagination: pagination(scope.count, page, size),
            meta: list_meta(setting, scope)
          )
        end

        def list_meta(setting, scope)
          enabled = setting.in_app_notifications_enabled
          {
            enabled:, show_bell: enabled && setting.notification_bell_enabled,
            show_tab: enabled && setting.notification_tab_enabled,
            unread_count: scope.unread.count, push_prompt: ::PushPermissionPromptSetting.effective.prompt
          }
        end

        def listed(enabled) = enabled ? current_candidate.candidate_notifications.listed : ::CandidateNotification.none

        def serialized(records)
          settings = ::CandidateNotificationSetting.all.index_by(&:message_code)
          records.map { |record| ::Candidates::NotificationSerializer.new(record, settings:).as_json }
        end

        def pagination(total, page, size)
          { page:, per_page: size, total_count: total, total_pages: (total.to_f / size).ceil }
        end

        def page_param(name)
          value = params.dig(:page, name)
          return if value.blank?

          number = Integer(value, exception: false)
          number&.positive? ? number : raise(InvalidQueryParameterError.new(field: "page.#{name}"))
        end
      end
    end
  end
end
