# frozen_string_literal: true

# Snapshots the campaign context in which a staff message was sent. Existing
# messages are assigned only when every linked recipient belonged to one
# non-null campaign; genuinely cross-campaign history remains unscoped.
class AddCampaignToAppAnnouncements < ActiveRecord::Migration[8.1]
  BACKFILL_SQL = <<~SQL.squish
    UPDATE app_announcements
    SET campaign_id = recipient_campaigns.campaign_id
    FROM (
      SELECT candidate_notifications.app_announcement_id,
             MIN(candidate_assignments.campaign_id) AS campaign_id
      FROM candidate_notifications
      INNER JOIN candidate_assignments
        ON candidate_assignments.id = candidate_notifications.candidate_assignment_id
      WHERE candidate_notifications.app_announcement_id IS NOT NULL
      GROUP BY candidate_notifications.app_announcement_id
      HAVING COUNT(DISTINCT candidate_assignments.campaign_id) = 1
         AND MIN(candidate_assignments.campaign_id) IS NOT NULL
    ) AS recipient_campaigns
    WHERE app_announcements.id = recipient_campaigns.app_announcement_id
  SQL

  def up
    add_reference :app_announcements, :campaign, foreign_key: { on_delete: :nullify }
    execute BACKFILL_SQL
  end

  def down
    remove_reference :app_announcements, :campaign, foreign_key: true
  end
end
