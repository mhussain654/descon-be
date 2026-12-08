# frozen_string_literal: true

module Admin
  module Exports
    # The finance payments list as CSV, from the same row data the page shows.
    class PaymentsCsv < ListCsv
      COLUMNS = %i[name file_number cnic payment_type fee_amount kuickpay_fee amount currency payment_status provider
                   external_reference voucher_number kuickpay_reference reconciliation paid_at created_at].freeze

      private

      def rows_for(ids)
        payments = ::Payment.where(id: ids)
                            .preload(:payment_reconciliation_findings, candidate_assignment: :candidate)
        in_order_of(payments, ids).map { |payment| ::Admin::Payments::PaymentSummarySerializer.new(payment).as_json }
      end

      def cells(row)
        row[:candidate].values_at(:full_name, :registration_number, :cnic) + payment_cells(row) +
          reference_cells(row) +
          [label(:reconciliation, row[:reconciliation_state]), local_time(row[:paid_at]), local_time(row[:created_at])]
      end

      def payment_cells(row)
        [label(:payment_type, row[:payment_type_code]), *row.values_at(:fee_amount, :kuickpay_fee_amount, :amount),
         row[:currency_code],
         label(:payment_status, row[:status]), label(:provider, row[:provider])]
      end

      def reference_cells(row)
        row.values_at(:external_reference, :voucher_number, :kuickpay_reference_number)
      end
    end
  end
end
