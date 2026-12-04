# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Downloads the candidate list as CSV, with the same search, filters, sort
      # and working campaign as the list itself (every match, not one page).
      # The file holds CNIC and passport numbers, so each download is audited.
      class CandidateExportsController < ProtectedStaffController
        include CsvDownload

        # Whoever may see the list may download it.
        def show
          authorize ::Candidate, :index?, policy_class: ::Admin::CandidatePolicy

          query = list_query
          export = ::Admin::Candidates::CsvExport.call(scope: query.sorted_scope)
          send_audited_csv(export, name: 'candidates', action_code: 'candidates_exported',
                                   applied_filters: query.applied_filters, count_key: :candidate_count)
        end

        private

        def list_query
          scope = policy_scope(::Candidate, policy_scope_class: ::Admin::CandidatePolicy::Scope)
          ::Admin::Candidates::IndexQuery.new(scope: campaign_selection.apply(scope), params:)
        end
      end
    end
  end
end
