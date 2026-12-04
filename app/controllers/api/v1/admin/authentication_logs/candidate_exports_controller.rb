# frozen_string_literal: true

module Api
  module V1
    module Admin
      module AuthenticationLogs
        # Downloads the Authentication page's Candidates tab as CSV, with its
        # search, filters and sort. Developer only, like the list.
        class CandidateExportsController < ProtectedStaffController
          include CsvDownload

          def show
            authorize ::Candidate, :index?, policy_class: ::Admin::AuthenticationLogPolicy

            scope = policy_scope(::Candidate, policy_scope_class: ::Admin::AuthenticationLogPolicy::Scope)
            query = ::Admin::AuthenticationLogs::CandidateIndexQuery.new(scope:, params:)
            export = ::Admin::Exports::CandidateSignInsCsv.call(scope: query.sorted_scope)
            send_audited_csv(export, name: 'candidate-sign-ins', action_code: 'candidate_sign_ins_exported',
                                     applied_filters: query.applied_filters)
          end
        end
      end
    end
  end
end
