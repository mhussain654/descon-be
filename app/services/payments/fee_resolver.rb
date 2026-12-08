# frozen_string_literal: true

module Payments
  # Active bills and settled payments keep their original amount. An override
  # belongs to the current assignment, so it cannot leak into a later placement.
  class FeeResolver
    def self.committed_payment(assignment)
      return if assignment.blank?

      assignment.payments.where(payment_type_code: 'onboarding_fee')
                .where('status_code = :paid OR (status_code = :pending AND checkout_expires_at > :now)',
                       paid: 'paid', pending: 'checkout_pending', now: Time.current)
                .latest_first.first
    end

    # The onboarding fee the company keeps, without KuickPay's voucher charge.
    def self.amount(assignment)
      committed_payment(assignment)&.fee_amount || assignment&.onboarding_fee_amount ||
        OnboardingFeeSetting.current.amount
    end

    # What the candidate pays by voucher: an open or paid payment's own amount, otherwise
    # the fee plus KuickPay's current charge per voucher (Payments::CreateVoucherService).
    def self.voucher_amount(assignment)
      committed_payment(assignment)&.amount || (amount(assignment) + kuickpay_voucher_fee)
    end

    def self.kuickpay_voucher_fee = OnboardingFeeSetting.current.kuickpay_voucher_fee
  end
end
