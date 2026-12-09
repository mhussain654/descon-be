# frozen_string_literal: true

module Api
  module V1
    module Admin
      # A short-lived link to a ready ZIP (Admin::DocumentDownloads::AccessService);
      # asked for on each click, never cached.
      class DocumentDownloadAccessesController < ProtectedStaffController
        def create
          authorize ::CandidateDocumentDownload, :show?, policy_class: ::Admin::CandidateDocumentDownloadPolicy

          result = ::Admin::DocumentDownloads::AccessService.call(actor: current_user, download:,
                                                                  request_id: request.request_id)
          response.set_header('Cache-Control', 'no-store, private')
          render_success(data: { url: result.url, expires_at: result.expires_at })
        end

        private

        def download
          policy_scope(::CandidateDocumentDownload, policy_scope_class: ::Admin::CandidateDocumentDownloadPolicy::Scope)
            .find_by!(public_id: params.expect(:document_download_id))
        end
      end
    end
  end
end
