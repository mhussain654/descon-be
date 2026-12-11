# frozen_string_literal: true

module Payments
  # Active bills and settled payments keep their original amount. An override
  # belongs to the current assignment, so it cannot leak into a later placement.
  class FeeResolver
    def self.committed_payment(assignment)
      return if assignment.blank?

      committed_payments.where(candidate_assignment: assignment).latest_first.first
    end

    # Settled onboarding payments and active unexpired bills, which keep their own amount.
    def self.committed_payments
      Payment.where(payment_type_code: 'onboarding_fee')
             .where('status_code = :paid OR (status_code = :pending AND checkout_expires_at > :now)',
                    paid: 'paid', pending: 'checkout_pending', now: Time.current)
    end

    # For a page of assignments at once, in two queries: { assignment id =>
    # { fee_amount:, voucher_amount:, own_fee: } }, as .amount and
    # .voucher_amount give them one by one. `own_fee` marks an amount set for
    # this candidate (an override or a bill already issued) rather than the default.
    def self.amounts_by_assignment(assignments)
      committed = committed_payments.where(candidate_assignment_id: assignments.map(&:id)).latest_first
                                    .group_by(&:candidate_assignment_id).transform_values(&:first)
      setting = OnboardingFeeSetting.current
      assignments.to_h do |assignment|
        [assignment.id, amounts_for(assignment, committed[assignment.id], setting)]
      end
    end

    def self.amounts_for(assignment, payment, setting)
      fee = payment&.fee_amount || assignment.onboarding_fee_amount || setting.amount
      { fee_amount: fee, voucher_amount: payment&.amount || (fee + setting.kuickpay_voucher_fee),
        own_fee: payment.present? || assignment.onboarding_fee_amount.present? }
    end
    private_class_method :amounts_for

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
