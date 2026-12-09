# frozen_string_literal: true

module Api
  module V1
    module Admin
      # One candidate's submitted documents as a ZIP, straight away, from the
      # Documents tab of their page. Audited like the bulk download.
      class CandidateDocumentArchivesController < ProtectedStaffController
        def show
          authorize ::CandidateDocumentDownload, :create?, policy_class: ::Admin::CandidateDocumentDownloadPolicy

          Tempfile.create(%w[documents .zip], binmode: true) do |file|
            file_count = ::Admin::DocumentDownloads::ArchiveWriter.new(candidates: [candidate], document_set: 'all')
                                                                  .write(file.path)
            raise ValidationError.new(message: I18n.t('api.errors.document_archive_empty')) if file_count.zero?

            record_audit!(file_count)
            send_archive(file.path)
          end
        end

        private

        def candidate
          @candidate ||= policy_scope(::Candidate, policy_scope_class: ::Admin::CandidatePolicy::Scope)
                         .includes(:candidate_assignments).find_by!(public_id: params.expect(:candidate_id))
        end

        def send_archive(path)
          response.set_header('Cache-Control', 'private, no-store')
          name = ::Admin::DocumentDownloads::FolderName.call(candidate, candidate.current_assignment)
          send_data File.binread(path), filename: "#{name}.zip", type: 'application/zip', disposition: 'attachment'
        end

        def record_audit!(file_count)
          ::AuditEvent.create!(
            actor: current_user, candidate:, candidate_assignment: candidate.current_assignment,
            entity_type: 'Candidate', entity_id: candidate.id, action_code: 'candidate_documents_archive_downloaded',
            request_id: request.request_id, occurred_at: Time.current, metadata: { file_count: }
          )
        end
      end
    end
  end
end
