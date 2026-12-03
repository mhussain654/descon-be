# frozen_string_literal: true

module Admin
  module AppAnnouncements
    # One message staff sent to the app: its wording, audience and sender.
    class AnnouncementSerializer
      def initialize(announcement)
        @announcement = announcement
      end

      def as_json(*)
        {
          id: @announcement.public_id,
          title_en: @announcement.title_en, title_ur: @announcement.title_ur,
          body_en: @announcement.body_en, body_ur: @announcement.body_ur,
          audience: audience, recipient_count: @announcement.recipient_count,
          created_by: ::Users::ActorReference.call(@announcement.created_by),
          created_at: @announcement.created_at.utc.iso8601
        }
      end

      private

      def audience
        candidate = @announcement.candidate
        {
          country_code: @announcement.filters['country_code'],
          workflow_stage_code: @announcement.filters['workflow_stage_code'],
          candidate: candidate && { id: candidate.public_id, full_name: candidate.full_name },
          chosen_candidates: @announcement.filters['chosen_candidates'] == true
        }
      end
    end
  end
end
