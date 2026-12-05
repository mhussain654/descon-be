# frozen_string_literal: true

# Links each staff message in a candidate's list to the announcement it came
# from, so the admin can show who received one. Messages already sent carry the
# announcement's public id in their dedupe key ("announcement:<id>:<candidate>").
class AddAppAnnouncementToCandidateNotifications < ActiveRecord::Migration[8.1]
  def up
    add_reference :candidate_notifications, :app_announcement,
                  foreign_key: { on_delete: :nullify },
                  index: { where: 'app_announcement_id IS NOT NULL' }

    execute <<~SQL.squish
      UPDATE candidate_notifications
      SET app_announcement_id = app_announcements.id
      FROM app_announcements
      WHERE candidate_notifications.message_code = 'announcement'
        AND split_part(candidate_notifications.dedupe_key, ':', 2) = app_announcements.public_id
    SQL
  end

  def down
    remove_reference :candidate_notifications, :app_announcement, foreign_key: true
  end
end
