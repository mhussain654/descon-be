# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Downloads the bulk call page's candidate list (for one call type) as
      # CSV, with the page's filters and working campaign.
      class BulkCallExportsController < ProtectedStaffController
        include CsvDownload

        def show
          authorize ::BulkCallBatch, :candidates?, policy_class: ::Admin::BulkCallPolicy

          voice = ::RobocallVoice.find_by!(public_id: params.expect(:robocall_voice_id))
          query = eligible_query(voice)
          export = ::Admin::Exports::BulkCallsCsv.call(scope: query.sorted_scope, voice:)
          send_audited_csv(export, name: 'bulk-calls', action_code: 'bulk_call_candidates_exported',
                                   applied_filters: used_filters(query))
        end

        private

        def used_filters(query)
          filters = query.narrowing_filters.merge(query.call_mode)
          query.stage_code ? filters.merge('status' => query.stage_code) : filters
        end

        def eligible_query(voice)
          scope = policy_scope(::Candidate, policy_scope_class: ::Admin::CandidatePolicy::Scope)
          ::Admin::BulkCalls::EligibleCandidatesQuery.new(scope: campaign_selection.apply(scope), params:, voice:)
        end
      end
    end
  end
end
