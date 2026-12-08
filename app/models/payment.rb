# frozen_string_literal: true

# A single payment attempt (e.g. the KuickPay onboarding fee) tied to a candidate's assignment,
# tracking its provider, amount, currency, and lifecycle status through checkout/paid/failed/cancelled.
class Payment < ApplicationRecord
  CODE_FORMAT = /\A[a-z0-9_]+\z/
  CURRENCY_FORMAT = /\A[A-Z]{3}\z/
  STATUS_CODES = %w[checkout_pending paid failed cancelled].freeze
  NORMALIZED_CODE_ATTRIBUTES = %i[payment_type_code status_code provider_code].freeze
  STRIPPED_STRING_ATTRIBUTES = %i[
    external_reference
    provider_order_id
    provider_session_id
    provider_transaction_id
    provider_status_code
    provider_response_code
    checkout_url
    voucher_number
    kuickpay_reference_number
    kuickpay_company_reference_number
  ].freeze

  belongs_to :candidate_assignment
  belongs_to :recorded_by, class_name: 'User', optional: true
  has_many :payment_events, dependent: :restrict_with_exception
  has_many :payment_reconciliation_findings, dependent: :restrict_with_exception

  before_validation :assign_public_id, on: :create
  before_validation :normalize_codes

  validates :public_id, presence: true, uniqueness: true
  validates :payment_type_code, :status_code, presence: true, format: { with: CODE_FORMAT }
  validates :currency_code, presence: true, format: { with: CURRENCY_FORMAT }
  validates :amount, numericality: { greater_than: 0 }
  validates :kuickpay_fee_amount, numericality: { greater_than_or_equal_to: 0 }
  validates :external_reference, uniqueness: true, allow_blank: true
  validates :provider_code, format: { with: CODE_FORMAT }, allow_blank: true
  # Not voucher_number: a candidate's KuickPay vouchers share one Kuickpay ID (see KuickpayVoucherAdapter).
  validates :provider_order_id, :provider_session_id, uniqueness: true, allow_blank: true
  validates :status_code, inclusion: { in: STATUS_CODES }

  scope :latest_first, -> { order(created_at: :desc, id: :desc) }

  # The onboarding fee the company keeps: `amount` is what the candidate pays, which for a
  # voucher includes KuickPay's own charge (`kuickpay_fee_amount`, kept by KuickPay).
  def fee_amount = amount - kuickpay_fee_amount

  # True if the payment has been completed successfully.
  def paid? = status_code == 'paid'

  # True if this payment is paid with a KuickPay voucher (consumer) number, not the card checkout.
  def voucher? = provider_code == 'kuickpay_voucher'

  # True if the payment is still awaiting the candidate completing checkout with the provider.
  def checkout_pending? = status_code == 'checkout_pending'

  private

  # Callback: assigns a public-facing UUID identifier when the payment is first created.
  def assign_public_id
    self.public_id ||= SecureRandom.uuid
  end

  # Callback: normalizes code-like and provider string attributes before validation.
  def normalize_codes
    normalize_code_attributes
    self.currency_code = currency_code.to_s.strip.upcase
    normalize_string_attributes
  end

  # Strips and downcases the payment type/status/provider code attributes.
  def normalize_code_attributes
    NORMALIZED_CODE_ATTRIBUTES.each do |attribute|
      self[attribute] = self[attribute].to_s.strip.downcase
    end
  end

  # Strips the provider reference/session/transaction string attributes, blanking empty ones.
  def normalize_string_attributes
    STRIPPED_STRING_ATTRIBUTES.each do |attribute|
      self[attribute] = self[attribute].to_s.strip.presence
    end
  end
end
