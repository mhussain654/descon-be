# frozen_string_literal: true

module Admin
  module AppAnnouncements
    # One candidate a staff message reached, with the wording saved for them.
    class RecipientSerializer
      def initialize(notification)
        @notification = notification
      end

      def as_json(*)
        candidate = @notification.candidate
        {
          id: @notification.public_id,
          candidate: { id: candidate.public_id, full_name: candidate.full_name,
                       mobile_number: candidate.mobile_number, cnic: candidate.cnic },
          title: wording('title'), body: wording('body'),
          sent_at: @notification.created_at.utc.iso8601
        }
      end

      private

      def wording(part)
        saved = @notification.variables.fetch(part, {})
        { en: saved['en'].to_s, ur: saved['ur'].to_s }
      end
    end
  end
end
