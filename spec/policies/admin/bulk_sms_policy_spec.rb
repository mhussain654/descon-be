# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::BulkSmsPolicy do
  before { ensure_staff_authorization_reference_data! }

  let(:developer) { create(:user, role: 'developer') }

  def actions(policy) = [policy.index?, policy.show?, policy.create?, policy.candidates?, policy.templates?]

  it 'lets staff with write on bulk communications send bulk SMS' do
    %w[developer admin mps].each do |role|
      expect(actions(described_class.new(create_staff_persona(role), BulkSmsBatch))).to all(be(true))
    end
  end

  it 'refuses staff without it' do
    %w[hr finance management].each do |role|
      expect(actions(described_class.new(create_staff_persona(role), BulkSmsBatch))).to all(be(false))
    end
  end

  describe Admin::BulkSmsPolicy::Scope do
    it 'resolves every batch for a permitted actor and none otherwise' do
      batch = create(:bulk_sms_batch)

      expect(described_class.new(developer, BulkSmsBatch).resolve).to contain_exactly(batch)
      expect(described_class.new(create(:user, role: 'executive'), BulkSmsBatch).resolve).to be_empty
    end
  end
end
