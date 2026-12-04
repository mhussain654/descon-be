# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Downloads the bulk SMS page's candidate list (for one message) as CSV,
      # with the page's filters and working campaign.
      class BulkSmsExportsController < ProtectedStaffController
        include CsvDownload

        def show
          authorize ::BulkSmsBatch, :candidates?, policy_class: ::Admin::BulkSmsPolicy

          message_code = sendable_message_code!(params.expect(:message_code))
          query = eligible_query(message_code)
          export = ::Admin::Exports::BulkSmsCsv.call(scope: query.sorted_scope, message_code:)
          send_audited_csv(export, name: 'bulk-sms', action_code: 'bulk_sms_candidates_exported',
                                   applied_filters: used_filters(query))
        end

        private

        def used_filters(query)
          filters = query.narrowing_filters.merge(query.send_mode)
          query.stage_code ? filters.merge('status' => query.stage_code) : filters
        end

        def sendable_message_code!(code)
          return code if ::CandidateSms::StartBulkBatch.sendable_templates.any? { |t| t.message_code == code }

          raise ValidationError.new(message: I18n.t('api.errors.bulk_sms_message_unavailable'), field: 'message_code')
        end

        def eligible_query(message_code)
          scope = policy_scope(::Candidate, policy_scope_class: ::Admin::CandidatePolicy::Scope)
          ::Admin::BulkSms::EligibleCandidatesQuery.new(scope: campaign_selection.apply(scope), params:, message_code:)
        end
      end
    end
  end
end
