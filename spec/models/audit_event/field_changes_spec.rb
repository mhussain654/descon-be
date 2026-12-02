# frozen_string_literal: true

require 'rails_helper'

RSpec.describe AuditEvent::FieldChanges do
  describe '.between' do
    it 'lists only the fields whose value changed, as [old, new]' do
      changes = described_class.between({ full_name: 'Ali', email: 'a@example.com', country: 'qatar' },
                                        { full_name: 'Ali Khan', email: 'a@example.com', country: 'saudi_arabia' })

      expect(changes).to eq('full_name' => ['Ali', 'Ali Khan'], 'country' => %w[qatar saudi_arabia])
    end

    it 'keeps only the last 4 characters of CNIC, passport and bank account numbers' do
      changes = described_class.between(
        { cnic: '3520212345671', passport_number: nil, next_of_kin_cnic: '3520298765432', account_number: '12' },
        { cnic: '3520212345679', passport_number: 'AB1234567', next_of_kin_cnic: nil, account_number: '0123456789' }
      )

      expect(changes).to eq('cnic' => %w[*********5671 *********5679], 'passport_number' => [nil, '*****4567'],
                            'next_of_kin_cnic' => ['*********5432', nil], 'account_number' => %w[** ******6789])
    end

    it 'shows dates as ISO 8601 and never a nested value' do
      changes = described_class.between({ issued_on: Date.new(2026, 1, 2), details: nil },
                                        { issued_on: Date.new(2026, 2, 3), details: { 'a' => 1 } })

      expect(changes).to eq('issued_on' => %w[2026-01-02 2026-02-03], 'details' => [nil, '(unavailable)'])
    end
  end

  describe '.display_value' do
    it 'leaves an already masked value as it is' do
      expect(described_class.display_value('cnic', '*********5671')).to eq('*********5671')
    end

    it 'masks a numeric identity number too' do
      expect(described_class.display_value('account_number', 1_234_567)).to eq('***4567')
    end
  end
end
