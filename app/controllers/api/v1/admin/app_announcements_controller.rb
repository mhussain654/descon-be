# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Messages staff send to candidates' in-app notification lists: the ones
      # already sent (`index`, newest first), one message's detail (`show`),
      # and sending a new one (`create`).
      class AppAnnouncementsController < ProtectedStaffController
        include IdempotentRequestHandling
        include AppAnnouncementAudience

        DEFAULT_PAGE_SIZE = 20
        MAX_PAGE_SIZE = 50
        CONTENT_PARAMS = %i[title_en title_ur body_en body_ur].freeze

        def index
          authorize_announcements

          page = page_param(:number) || 1
          size = page_param(:size) || DEFAULT_PAGE_SIZE
          raise InvalidQueryParameterError.new(field: 'page.size') if size > MAX_PAGE_SIZE

          render_announcements(page, size)
        end

        def show
          authorize_announcements

          announcement = announcement_scope.includes(:created_by, :candidate).find_by!(public_id: params.expect(:id))
          render_success(data: serialized(announcement))
        end

        def create
          authorize_announcements

          # Digested, so the stored fingerprint never holds a CNIC.
          fingerprint = Digest::SHA256.hexdigest(create_params.to_h.to_json)
          render_idempotent_response(scope: 'admin.app_announcements.create', subject: current_user,
                                     fingerprint:, required: true) do
            success_payload(data: serialized(send_announcement!), status: :created)
          end
        end

        private

        def authorize_announcements
          authorize(::AppAnnouncement, policy_class: ::Admin::AppAnnouncementPolicy)
        end

        def send_announcement!
          ::AppAnnouncements::Send.call(
            actor: current_user, content: create_params.slice(*CONTENT_PARAMS),
            audience: audience(create_params.slice(*AppAnnouncementAudience::AUDIENCE_KEYS)),
            request_id: request.request_id
          )
        end

        def create_params
          @create_params ||= params.expect(app_announcement: CONTENT_PARAMS + AppAnnouncementAudience::AUDIENCE_PARAMS)
        end

        def render_announcements(page, size)
          sent = announcement_scope
          records = sent.includes(:created_by, :candidate).order(created_at: :desc, id: :desc)
          total = sent.count

          render_collection(
            data: records.offset((page - 1) * size).limit(size).map { |record| serialized(record) },
            pagination: { page:, per_page: size, total_count: total, total_pages: (total.to_f / size).ceil }
          )
        end

        def announcement_scope
          policy_scope(::AppAnnouncement, policy_scope_class: ::Admin::AppAnnouncementPolicy::Scope)
        end

        def page_param(name)
          value = params.dig(:page, name)
          return if value.blank?

          number = Integer(value, exception: false)
          number&.positive? ? number : raise(InvalidQueryParameterError.new(field: "page.#{name}"))
        end

        def serialized(announcement)
          ::Admin::AppAnnouncements::AnnouncementSerializer.new(announcement).as_json
        end
      end
    end
  end
end
