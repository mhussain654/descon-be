# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Downloads the candidate list as CSV, with the same search, filters, sort
      # and working campaign as the list itself (every match, not one page).
      # The file holds CNIC and passport numbers, so each download is audited.
      class CandidateExportsController < ProtectedStaffController
        # Whoever may see the list may download it.
        def show
          authorize ::Candidate, :index?, policy_class: ::Admin::CandidatePolicy

          query = list_query
          export = ::Admin::Candidates::CsvExport.call(scope: query.sorted_scope)
          record_audit!(export, query.applied_filters)
          send_csv(export.content)
        end

        private

        def list_query
          scope = policy_scope(::Candidate, policy_scope_class: ::Admin::CandidatePolicy::Scope)
          ::Admin::Candidates::IndexQuery.new(scope: campaign_selection.apply(scope), params:)
        end

        # Which filters were used, never their values: a search can be a CNIC or
        # a mobile number.
        def record_audit!(export, applied_filters)
          filter_codes = applied_filters.keys
          filter_codes += ['search'] if params[:search].to_s.strip.present?

          ::AuditEvent.create!(
            actor: current_user, entity_type: 'User', entity_id: current_user.id,
            action_code: 'candidates_exported', request_id: request.request_id, occurred_at: Time.current,
            metadata: { candidate_count: export.candidate_count, filter_codes: }
          )
        end

        def send_csv(content)
          response.set_header('Cache-Control', 'private, no-store')
          send_data content, filename: "candidates-#{Time.zone.today.iso8601}.csv",
                             type: 'text/csv; charset=utf-8', disposition: 'attachment'
        end
      end
    end
  end
end
