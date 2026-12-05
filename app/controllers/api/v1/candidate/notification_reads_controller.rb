# frozen_string_literal: true

module Api
  module V1
    module Candidate
      # Marks one notification, or all of the candidate's notifications, as read.
      class NotificationReadsController < ProtectedController
        def create
          authorize current_candidate, :read?, policy_class: ::Candidates::NotificationPolicy

          params[:notification_id].present? ? mark_one : mark_all
          render_success(data: { unread_count: current_candidate.candidate_notifications.listed.unread.count })
        end

        private

        # Looked up among the candidate's own, so another candidate's id is not found.
        def mark_one
          current_candidate.candidate_notifications.find_by!(public_id: params.expect(:notification_id)).mark_read!
        end

        def mark_all
          now = Time.current
          current_candidate.candidate_notifications.unread.update_all(read_at: now, updated_at: now) # rubocop:disable Rails/SkipsModelValidations -- timestamps only
        end
      end
    end
  end
end
