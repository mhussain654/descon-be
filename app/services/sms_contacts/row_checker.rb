# frozen_string_literal: true

module SmsContacts
  # Checks the rows SpreadsheetReader read from a contact file: each mobile
  # number normalized to +92...; a row whose number is missing, not a Pakistani
  # mobile number, or already used by an earlier row is `invalid` with why.
  # The optional values are tidied (spaces squeezed, at most 100 characters,
  # passport upper-cased); blank cells are left out.
  class RowChecker < ApplicationService
    TEXT_LIMIT = 100

    # The optional values of a contact, tidied; nil where blank.
    def self.profile(values)
      text = ->(value) { value.to_s.squish.first(TEXT_LIMIT).presence }
      { full_name: text.call(values['full_name']), cnic: text.call(values['cnic']),
        passport_number: text.call(values['passport_number'])&.upcase,
        campaign_name: text.call(values['campaign_name']) }
    end

    def initialize(rows:)
      @rows = rows
    end

    # [{ row_number:, mobile_number:, error_code:, status:, profile: { full_name:, ... } }]
    def call
      seen = Set.new
      @rows.map do |row|
        mobile_number, error_code = checked_mobile_number(row.values['mobile_number'], seen)
        { row_number: row.row_number, mobile_number:, error_code:, status: error_code ? 'invalid' : 'valid',
          profile: profile_values(row.values) }
      end
    end

    private

    # The normalized number and nil, or what is wrong with it (the raw value is kept to show).
    def checked_mobile_number(raw, seen)
      return ['', 'mobile_number_missing'] if raw.blank?

      normalized = PhoneNumbers::Normalizer.call(raw)
      unless SmsContact::MOBILE_NUMBER_FORMAT.match?(normalized)
        return [raw.to_s.first(TEXT_LIMIT), 'mobile_number_invalid']
      end
      return [normalized, 'duplicate_mobile_number'] unless seen.add?(normalized)

      [normalized, nil]
    end

    def profile_values(values) = self.class.profile(values).compact
  end
end
