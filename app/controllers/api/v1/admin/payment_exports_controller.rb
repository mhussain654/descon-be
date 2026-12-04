# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Downloads the finance payments list as CSV, with the page's search,
      # filters, sort and working campaign.
      class PaymentExportsController < ProtectedStaffController
        include CsvDownload

        def show
          authorize ::Payment, :index?, policy_class: ::Admin::PaymentPolicy

          scope = policy_scope(::Payment, policy_scope_class: ::Admin::PaymentPolicy::Scope)
          query = ::Admin::Payments::IndexQuery.new(
            scope: campaign_selection.apply_to_assignment_records(scope), params:
          )
          export = ::Admin::Exports::PaymentsCsv.call(scope: query.sorted_scope)
          send_audited_csv(export, name: 'payments', action_code: 'payments_exported',
                                   applied_filters: query.applied_filters)
        end
      end
    end
  end
end
