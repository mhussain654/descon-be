# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::RobocallVoicePolicy do
  # db:seed (run when CI prepares the test database) installs the starter call types for real.
  before do
    RobocallVoice.delete_all
    ensure_staff_authorization_reference_data!
  end

  let(:admin) { create(:user, role: 'developer') }
  let(:finance) { create(:user, :finance) }

  it 'lets a permitted staff member read and change the library' do
    policy = described_class.new(admin, RobocallVoice)

    expect([policy.index?, policy.create?, policy.update?]).to all(be(true))
  end

  it 'lets a Business Unit Admin pick a call type but not change the library (a settings change)' do
    admin = create(:user, role: 'business_unit_admin', module_levels_by_code: { calls_and_sms: 'write' })
    policy = described_class.new(admin, RobocallVoice)

    expect([policy.index?, policy.create?, policy.update?]).to eq([true, false, false])
  end

  it 'refuses everything to staff with neither call permission' do
    policy = described_class.new(finance, RobocallVoice)

    expect([policy.index?, policy.create?, policy.update?]).to all(be(false))
  end

  it 'lets a staff member who can only trigger calls read the library but not change it' do
    trigger_only = create(:user, role: 'super_user')
    allow(trigger_only).to receive(:permission?) { |code| code == 'trigger_ai_calls' }
    policy = described_class.new(trigger_only, RobocallVoice)

    expect([policy.index?, policy.create?, policy.update?]).to eq([true, false, false])
  end

  describe Admin::RobocallVoicePolicy::Scope do
    it 'resolves the voices for a permitted actor and none otherwise' do
      voice = create(:robocall_voice)

      expect(described_class.new(admin, RobocallVoice).resolve).to contain_exactly(voice)
      expect(described_class.new(finance, RobocallVoice).resolve).to be_empty
    end
  end
end
