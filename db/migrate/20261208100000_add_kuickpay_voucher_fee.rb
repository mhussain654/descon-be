# frozen_string_literal: true

# KuickPay keeps a fixed charge (e.g. Rs 60) from every voucher payment. The
# setting holds the current charge; each payment keeps the charge added to its
# own amount, so `amount - kuickpay_fee_amount` is the fee the company keeps.
# Existing payments carried no charge, so they default to 0.
class AddKuickpayVoucherFee < ActiveRecord::Migration[8.1]
  def change
    add_column :onboarding_fee_settings, :kuickpay_voucher_fee, :decimal, precision: 10, scale: 2,
                                                                          null: false, default: 0
    add_check_constraint :onboarding_fee_settings, 'kuickpay_voucher_fee >= 0',
                         name: 'onboarding_fee_kuickpay_voucher_fee_not_negative'

    add_column :payments, :kuickpay_fee_amount, :decimal, precision: 12, scale: 2, null: false, default: 0
    add_check_constraint :payments, 'kuickpay_fee_amount >= 0 AND kuickpay_fee_amount < amount',
                         name: 'payments_kuickpay_fee_amount_range'
  end
end
