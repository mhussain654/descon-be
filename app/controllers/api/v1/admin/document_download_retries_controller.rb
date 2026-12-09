# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Asks again for a failed or expired ZIP (Admin::DocumentDownloads::RetryService).
      class DocumentDownloadRetriesController < ProtectedStaffController
        include IdempotentRequestHandling

        def create
          authorize ::CandidateDocumentDownload, :create?, policy_class: ::Admin::CandidateDocumentDownloadPolicy

          render_idempotent_response(scope: 'admin.document_downloads.retry', subject: current_user,
                                     fingerprint: Digest::SHA256.hexdigest(download.public_id), required: true) do
            success_payload(data: serialized(retry!), status: :created)
          end
        end

        private

        def retry!
          ::Admin::DocumentDownloads::RetryService.call(actor: current_user, download:, request_id: request.request_id)
        end

        def serialized(record) = ::Admin::DocumentDownloads::DownloadSerializer.new(record).as_json

        def download
          @download ||= policy_scope(::CandidateDocumentDownload,
                                     policy_scope_class: ::Admin::CandidateDocumentDownloadPolicy::Scope)
                        .find_by!(public_id: params.expect(:document_download_id))
        end
      end
    end
  end
end
