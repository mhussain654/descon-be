# frozen_string_literal: true

module Admin
  # The Download documents page and a candidate's own documents ZIP: the
  # developer-only `download_candidate_documents` until a developer gives it
  # to another role, since a ZIP holds many passports and CNICs.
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

        scope.all
      end
    end
  end
end
