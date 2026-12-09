# frozen_string_literal: true

module Admin
  module DocumentDownloads
    class BuildArchiveJob < ApplicationJob
      queue_as :default

      discard_on ActiveRecord::RecordNotFound

      def perform(download_id)
        ::Admin::DocumentDownloads::BuildService.call(download: ::CandidateDocumentDownload.find(download_id))
      end
    end
  end
end
