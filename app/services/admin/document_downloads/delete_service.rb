# frozen_string_literal: true

module Admin
  module DocumentDownloads
    # Deletes a ready ZIP's file at once, so a staff member who has downloaded
    # it need not leave gigabytes on the disk for the two days. The file is
    # removed from storage before the row is marked deleted, so a failed
    # removal leaves it ready, not lost. The row stays as history; audited.
    class DeleteService < ApplicationService
      def initialize(actor:, download:, request_id:)
        @actor = actor
        @download = download
        @request_id = request_id
      end

      def call
        raise ValidationError.new(message: I18n.t('api.errors.document_download_not_deletable')) unless deletable?

        CandidateDocumentDownload.transaction do
          @download.archive.purge
          @download.update!(status: 'deleted')
          record_audit!
        end
        @download
      end

      private

      def deletable? = @download.status == 'ready'

      def record_audit!
        AuditEvent.create!(
          actor: @actor, entity_type: 'CandidateDocumentDownload', entity_id: @download.id,
          action_code: 'candidate_documents_download_deleted', request_id: @request_id, occurred_at: Time.current,
          metadata: @download.slice(:candidate_count, :document_set, :candidate_set, :byte_size)
        )
      end
    end
  end
end
