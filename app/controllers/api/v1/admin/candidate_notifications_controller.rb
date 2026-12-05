# frozen_string_literal: true

module Api
  module V1
    module Admin
      # The candidate page's Notifications tab: what is in this candidate's
      # in-app list, newest first, and whether they have read it.
      class CandidateNotificationsController < ProtectedStaffController
        DEFAULT_PAGE_SIZE = 20
        MAX_PAGE_SIZE = 50

        def index
          authorize ::AppAnnouncement, policy_class: ::Admin::AppAnnouncementPolicy

          page = page_param(:number) || 1
          size = page_param(:size) || DEFAULT_PAGE_SIZE
          raise InvalidQueryParameterError.new(field: 'page.size') if size > MAX_PAGE_SIZE

          response.headers['Cache-Control'] = 'private, no-store'
          render_notifications(page, size)
        end

        private

        def render_notifications(page, size)
          scope = candidate.candidate_notifications.listed
          total = scope.count

          render_collection(
            data: serialized(scope.newest_first.offset((page - 1) * size).limit(size)),
            pagination: { page:, per_page: size, total_count: total, total_pages: (total.to_f / size).ceil },
            meta: { enabled: ::AppFeatureSetting.current.in_app_notifications_enabled }
          )
        end

        def candidate
          policy_scope(::Candidate, policy_scope_class: ::Admin::CandidateWorkflowPolicy::Scope)
            .find_by!(public_id: params.expect(:candidate_id))
        end

        def serialized(records)
          settings = ::CandidateNotificationSetting.all.index_by(&:message_code)
          records.map do |record|
            ::Candidates::NotificationSerializer.new(record, settings:).as_json
                                                .merge(read_at: record.read_at&.utc&.iso8601)
          end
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
