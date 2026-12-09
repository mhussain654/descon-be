# frozen_string_literal: true

module Admin
  module DocumentDownloads
    # Deletes ZIPs past their two days, keeping the row as history, and marks
    # as failed any build that never finished (its worker stopped).
    class PurgeExpiredService < ApplicationService
      STUCK_AFTER = 6.hours

      def call
        CandidateDocumentDownload.where(status: 'ready', expires_at: ..Time.current).find_each do |download|
          download.archive.purge
          download.update!(status: 'expired')
        end
        CandidateDocumentDownload.where(status: %w[queued building],
                                        created_at: ..STUCK_AFTER.ago).find_each do |download|
          download.update!(status: 'failed', completed_at: Time.current)
        end
      end
    end
  end
end
