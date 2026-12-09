# frozen_string_literal: true

module Admin
  module DocumentDownloads
    # A link to a ready ZIP that works for LINK_TTL only, so a copied link soon
    # stops working; each one is audited.
    class AccessService < ApplicationService
      LINK_TTL = 5.minutes

      Result = Struct.new(:url, :expires_at, keyword_init: true)

      def initialize(actor:, download:, request_id:)
        @actor = actor
        @download = download
        @request_id = request_id
      end

      def call
        unless @download.downloadable?
          raise ValidationError.new(message: I18n.t('api.errors.document_download_unavailable'))
        end

        expires_at = LINK_TTL.from_now
        record_audit!
        Result.new(url: url(expires_at), expires_at: expires_at.utc.iso8601)
      end

      private

      def url(expires_at)
        blob = @download.archive.blob
        Rails.application.routes.url_helpers.rails_service_blob_proxy_path(
          blob.signed_id(expires_at:), blob.filename, disposition: 'attachment', only_path: true
        )
      end

      def record_audit!
        AuditEvent.create!(
          actor: @actor, entity_type: 'CandidateDocumentDownload', entity_id: @download.id,
          action_code: 'candidate_documents_download_accessed', request_id: @request_id, occurred_at: Time.current,
          metadata: { candidate_count: @download.candidate_count, document_set: @download.document_set }
        )
      end
    end
  end
end
