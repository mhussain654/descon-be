# frozen_string_literal: true

module Admin
  module DocumentDownloads
    # Asks again for a ZIP that failed, expired or was deleted: a new single ZIP of the same
    # candidates and documents, queued like any other. The old row stays as
    # history. Audited like a new request, with the one it repeats.
    class RetryService < ApplicationService
      RETRYABLE = %w[failed expired deleted].freeze

      def initialize(actor:, download:, request_id:)
        @actor = actor
        @download = download
        @request_id = request_id
      end

      def call
        unless RETRYABLE.include?(@download.current_status)
          raise ValidationError.new(message: I18n.t('api.errors.document_download_not_retryable'))
        end

        copy = CandidateDocumentDownload.transaction { create_copy! }
        BuildArchiveJob.perform_later(copy.id)
        copy
      end

      private

      def create_copy!
        CandidateDocumentDownload.create!(
          requested_by: @actor, campaign: @download.campaign, document_set: @download.document_set,
          candidate_set: @download.candidate_set, craft_name: @download.craft_name,
          candidate_ids: @download.candidate_ids, candidate_count: @download.candidate_count,
          estimated_byte_size: @download.estimated_byte_size, filter_codes: @download.filter_codes,
          document_type_codes: @download.document_type_codes
        ).tap { |copy| record_audit!(copy) }
      end

      def record_audit!(copy)
        AuditEvent.create!(
          actor: @actor, entity_type: 'CandidateDocumentDownload', entity_id: copy.id,
          action_code: 'candidate_documents_download_retried', request_id: @request_id, occurred_at: Time.current,
          metadata: copy.slice(:candidate_count, :document_set, :candidate_set, :filter_codes, :document_type_codes)
                        .merge('retry_of_id' => @download.id)
        )
      end
    end
  end
end
