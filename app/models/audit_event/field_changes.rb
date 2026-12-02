# frozen_string_literal: true

class AuditEvent
  # The old and new value of each field a change touched, as stored in an audit
  # event's `changes` metadata: { 'full_name' => ['Ali', 'Ali Khan'] }.
  #
  # Identity and bank numbers (CNIC, passport, account number, IBAN) keep only
  # their last 4 characters, so the log shows that they changed without ever
  # holding the full number (AGENTS.md: never log complete CNICs, passport
  # numbers or bank details). Masking an already masked value changes nothing,
  # so the audit log can apply it again when reading.
  module FieldChanges
    MASKED_FIELD_PATTERN = /cnic|passport|account_number|iban/
    VISIBLE_TAIL = 4

    # { field => [old, new] } for every field of `after` whose value differs from `before`.
    def self.between(before, after)
      after.each_with_object({}) do |(field, value), changes|
        old_value = before[field]
        next if old_value == value

        changes[field.to_s] = [display_value(field, old_value), display_value(field, value)]
      end
    end

    # A value as the audit log may show it: plain text, a number, true/false or nil, masked when it is an identity
    # or bank number. Anything else (a nested hash or list) is never shown.
    def self.display_value(field, value)
      value = value.iso8601 if value.respond_to?(:iso8601)
      case value
      when nil, true, false, Numeric then masked?(field) && value.is_a?(Numeric) ? mask(value.to_s) : value
      when String then masked?(field) ? mask(value) : value
      else '(unavailable)'
      end
    end

    def self.masked?(field) = field.to_s.match?(MASKED_FIELD_PATTERN)

    def self.mask(text)
      return '*' * text.length if text.length <= VISIBLE_TAIL

      "#{'*' * (text.length - VISIBLE_TAIL)}#{text[-VISIBLE_TAIL..]}"
    end
    private_class_method :masked?, :mask
  end
end
