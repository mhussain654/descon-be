# frozen_string_literal: true

# Staff can delete a ready documents ZIP before its two days are up; the row
# stays as history with the status `deleted`.
class AllowDeletedDownloadStatus < ActiveRecord::Migration[8.1]
  OLD = "status IN ('queued', 'building', 'ready', 'failed', 'expired')"
  NEW = "status IN ('queued', 'building', 'ready', 'failed', 'expired', 'deleted')"
  NAME = 'candidate_document_downloads_status'

  def up
    remove_check_constraint :candidate_document_downloads, name: NAME
    add_check_constraint :candidate_document_downloads, NEW, name: NAME
  end

  def down
    execute "UPDATE candidate_document_downloads SET status = 'expired' WHERE status = 'deleted'"
    remove_check_constraint :candidate_document_downloads, name: NAME
    add_check_constraint :candidate_document_downloads, OLD, name: NAME
  end
end
