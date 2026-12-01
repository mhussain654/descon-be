# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::BulkSmsPolicy do
  before { ensure_staff_authorization_reference_data! }

  let(:developer) { create(:user, role: 'developer') }

  def actions(policy) = [policy.index?, policy.show?, policy.create?, policy.candidates?, policy.templates?]

  it 'lets the developer send bulk SMS' do
    expect(actions(described_class.new(developer, BulkSmsBatch))).to all(be(true))
  end

  it 'refuses every other role, admin included' do
    %w[admin hr mps finance].each do |role|
      expect(actions(described_class.new(create(:user, role:), BulkSmsBatch))).to all(be(false))
    end
  end

  describe Admin::BulkSmsPolicy::Scope do
    it 'resolves every batch for the developer and none otherwise' do
      batch = create(:bulk_sms_batch)

      expect(described_class.new(developer, BulkSmsBatch).resolve).to contain_exactly(batch)
      expect(described_class.new(create(:user, role: 'admin'), BulkSmsBatch).resolve).to be_empty
    end
  end
end
