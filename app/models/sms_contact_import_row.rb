# frozen_string_literal: true

# One row of an uploaded contact file and what became of it: `valid` (it is, or
# updated, the linked contact) or `invalid` with why -- its mobile number is
# missing, not a Pakistani mobile number, or repeats an earlier row of the file.
class SmsContactImportRow < ApplicationRecord
  STATUSES = %w[valid invalid].freeze
  ERROR_CODES = %w[mobile_number_missing mobile_number_invalid duplicate_mobile_number].freeze

  belongs_to :sms_contact_import, inverse_of: :rows
  belongs_to :sms_contact, optional: true, inverse_of: :import_rows

  validates :row_number, numericality: { only_integer: true, greater_than: 0 }
  validates :status, inclusion: { in: STATUSES }
  validates :error_code, inclusion: { in: ERROR_CODES }, allow_nil: true
end
