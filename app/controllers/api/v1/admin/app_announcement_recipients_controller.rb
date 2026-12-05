# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Who one sent message reached: each candidate with the copy they were
      # sent, by name.
      class AppAnnouncementRecipientsController < ProtectedStaffController
        DEFAULT_PAGE_SIZE = 20
        MAX_PAGE_SIZE = 50

        def index
          authorize ::AppAnnouncement, policy_class: ::Admin::AppAnnouncementPolicy

          page = page_param(:number) || 1
          size = page_param(:size) || DEFAULT_PAGE_SIZE
          raise InvalidQueryParameterError.new(field: 'page.size') if size > MAX_PAGE_SIZE

          response.headers['Cache-Control'] = 'private, no-store'
          render_recipients(page, size)
        end

        private

        def render_recipients(page, size)
          scope = recipients
          total = scope.count
          records = scope.includes(:candidate, :candidate_assignment)
                         .order('candidates.full_name', :id)
                         .offset((page - 1) * size).limit(size)

          render_collection(
            data: records.map { |record| ::Admin::AppAnnouncements::RecipientSerializer.new(record).as_json },
            pagination: { page:, per_page: size, total_count: total, total_pages: (total.to_f / size).ceil }
          )
        end

        def recipients
          visible = policy_scope(::Candidate, policy_scope_class: ::Admin::CandidatePolicy::Scope)
          notifications = campaign_selection.apply_to_assignment_records(announcement.candidate_notifications)

          notifications.joins(:candidate).merge(visible)
        end

        def announcement
          policy_scope(::AppAnnouncement, policy_scope_class: ::Admin::AppAnnouncementPolicy::Scope)
            .find_by!(public_id: params.expect(:app_announcement_id))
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
