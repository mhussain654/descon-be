# frozen_string_literal: true

module Payments
  class EligibilityResultBuilder < ApplicationService
    Params = Struct.new(
      :candidate,
      :configuration,
      :assignment,
      :current_stage_code,
      :eligible,
      :blocking_reasons,
      :checkout_available,
      :voucher_available,
      keyword_init: true
    )

    def initialize(**params) = @params = Params.new(**params)

    def call
      Payments::EligibilityResult.new(
        **base_attributes,
        **stage_attributes,
        **payment_attributes,
        latest_payment: latest_payment
      )
    end

    private

    def base_attributes
      {
        candidate: @params.candidate,
        assignment: @params.assignment,
        eligible: @params.eligible,
        checkout_available: @params.checkout_available,
        voucher_available: @params.voucher_available == true,
        blocking_reasons: @params.blocking_reasons,
        **open_payment_attributes
      }
    end

    # A way of paying switched off in App Settings hides its open code or checkout at once.
    def open_payment_attributes
      assignment = @params.assignment
      {
        open_voucher: (Payments::OpenPayments.voucher(assignment) if AppFeatureSetting.enabled?(:voucher_payment)),
        card_checkout_open: AppFeatureSetting.enabled?(:card_payment) && Payments::OpenPayments.card_checkout_open?(assignment)
      }
    end

    def stage_attributes
      {
        required_stage_code: 'fee_pending',
        current_stage_code: @params.current_stage_code
      }
    end

    def payment_attributes
      {
        amount: candidate_amount,
        currency_code: @params.configuration.currency_code
      }
    end

    # With vouchers on, the candidate is shown the voucher total, KuickPay's charge included.
    def candidate_amount
      return Payments::FeeResolver.voucher_amount(@params.assignment) if @params.voucher_available

      Payments::FeeResolver.amount(@params.assignment)
    end

    def latest_payment
      return if @params.assignment.blank?

      @params.assignment.payments.latest_first.first
    end
  end
end
