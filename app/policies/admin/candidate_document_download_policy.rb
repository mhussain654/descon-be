# frozen_string_literal: true

module Admin
  # The Download documents page and a candidate's own documents ZIP: write on
  # the bulk downloads module (`download_candidate_documents`), which an
  # Executive lacks by default, since a ZIP holds many passports and CNICs.
  # Deleting a ZIP takes delete on that module.
  class CandidateDocumentDownloadPolicy < ApplicationPolicy
    def index? = allowed?
    def show? = allowed?
    def create? = allowed?
    def destroy? = permission_granted?('delete_candidate_document_zips')

    private

    def allowed? = permission_granted?('download_candidate_documents')

    class Scope < Scope
      def resolve
        return scope.none unless permission_granted?('download_candidate_documents')

        data_scope.campaign_records(scope.all, owner: :requested_by)
      end
    end
  end
end
