# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Access::RoleDefaults do
  describe '.levels_for' do
    it 'starts a Super User at the top of every business module, without developer tools' do
      levels = described_class.levels_for('super_user')

      expect(levels.values_at('candidates', 'global_announcements', 'audit_log', 'system_logs'))
        .to eq(%w[manage manage read read])
      expect(levels.keys).not_to include('developer_tools')
    end

    it 'starts a Business Unit Admin on its own work at write, without settings or global announcements' do
      levels = described_class.levels_for('business_unit_admin')

      expect(levels.values_at('documents', 'document_approval', 'payments')).to eq(%w[write write read])
      expect(levels.keys).not_to include('settings', 'global_announcements', 'workflow_corrections')
    end

    it 'starts an Executive without calls, SMS, approvals, payments or bulk downloads' do
      levels = described_class.levels_for('executive')

      expect(levels.values_at('candidates', 'identity_fields')).to eq(%w[write read])
      expect(levels.keys).not_to include('calls_and_sms', 'document_approval', 'bulk_downloads', 'payments')
    end

    it 'puts developer at the top of every module' do
      levels = described_class.levels_for('developer')

      expect(levels.size).to eq(AccessModule::SYSTEM_MODULES.size)
      expect(levels.values_at('system_logs', 'audit_log', 'developer_tools')).to eq(%w[manage read manage])
    end

    it 'gives a role it does not know nothing' do
      expect(described_class.levels_for('visitor')).to eq({})
      expect(described_class.levels_for('hr')).to eq({})
    end
  end
end
