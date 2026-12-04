# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Downloads the Mobilization list as CSV, with the page's search, filters,
      # sort and working campaign.
      class MobilizationExportsController < ProtectedStaffController
        include CsvDownload

        def show
          authorize ::Candidate, :index?, policy_class: ::Admin::CandidatePolicy

          scope = policy_scope(::Candidate, policy_scope_class: ::Admin::CandidatePolicy::Scope)
          query = ::Admin::Mobilizations::IndexQuery.new(candidate_scope: campaign_selection.apply(scope), params:)
          export = ::Admin::Exports::MobilizationsCsv.call(scope: query.sorted_scope)
          send_audited_csv(export, name: 'mobilizations', action_code: 'mobilizations_exported',
                                   applied_filters: query.applied_filters)
        end
      end
    end
  end
end
