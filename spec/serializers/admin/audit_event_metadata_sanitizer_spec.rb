# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::AuditEventMetadataSanitizer do
  describe '.sanitize' do
    it 'keeps an approved id/code/date/count key with its value unchanged' do
      metadata = {
        'candidate_public_id' => 'abc-123',
        'provider_status_code' => 'settled',
        'checkout_expires_at' => '2026-09-07T00:00:00Z',
        'total_rows' => 42
      }

      expect(described_class.sanitize(metadata)).to eq(metadata)
    end

    it 'drops a blocked key even when its value looks harmless' do
      expect(described_class.sanitize('reason' => 'x', 'field' => 'status_code')).to eq({})
    end

    %w[reason field previous_value new_value details evidence].each do |key|
      it "always drops the sensitive key \"#{key}\"" do
        expect(described_class.sanitize(key => 'anything')).to eq({})
      end
    end

    it 'drops a key that matches no approved suffix or exact name' do
      expect(described_class.sanitize('some_future_unreviewed_field' => 'x')).to eq({})
    end

    it 'never renders a nested object, even under an approved-looking key' do
      result = described_class.sanitize('metadata_code' => { 'role' => 'super_user', 'staff_state' => 'active' })

      expect(result['metadata_code']).to eq('(unavailable)')
    end

    it 'summarizes an array of nested objects by count rather than exposing their contents' do
      result = described_class.sanitize('required_requirement_codes' => [{ 'a' => 1 }, { 'b' => 2 }])

      expect(result['required_requirement_codes']).to eq('(2 items)')
    end

    it 'keeps an array of primitive values as-is' do
      result = described_class.sanitize('required_requirement_codes' => %w[passport cnic_front])

      expect(result['required_requirement_codes']).to eq(%w[passport cnic_front])
    end

    it 'keeps null values' do
      expect(described_class.sanitize('completed_at' => nil)).to eq('completed_at' => nil)
    end

    it 'returns an empty hash for blank metadata' do
      expect(described_class.sanitize({})).to eq({})
      expect(described_class.sanitize(nil)).to eq({})
    end

    it 'shows before/after values field by field, masking identity numbers' do
      result = described_class.sanitize('before' => { 'role' => 'executive', 'cnic' => '3520212345671' },
                                        'after' => { 'role' => 'super_user', 'cnic' => '3520212345679' },
                                        'status_code' => 'role_updated')

      expect(result).to eq('before' => { 'role' => 'executive', 'cnic' => '*********5671' },
                           'after' => { 'role' => 'super_user', 'cnic' => '*********5679' },
                           'status_code' => 'role_updated')
    end

    it 'shows each changed field as [old, new], masking identity and bank numbers' do
      result = described_class.sanitize('changes' => { 'full_name' => ['Ali', 'Ali Khan'],
                                                       'passport_number' => %w[AB1234567 AB7654321],
                                                       'account_number' => [nil, '0123456789'] })

      expect(result['changes']).to eq('full_name' => ['Ali', 'Ali Khan'],
                                      'passport_number' => %w[*****4567 *****4321],
                                      'account_number' => [nil, '******6789'])
    end

    it 'never shows a nested value inside a change, or a change that is not an [old, new] pair' do
      result = described_class.sanitize('changes' => { 'details' => [{ 'a' => 1 }, 'x'], 'odd' => 'value' },
                                        'before' => { 'nested' => { 'a' => 1 } }, 'after' => 'not a hash')

      expect(result).to eq('changes' => { 'details' => ['(unavailable)', 'x'] },
                           'before' => { 'nested' => '(unavailable)' })
    end
  end
end
