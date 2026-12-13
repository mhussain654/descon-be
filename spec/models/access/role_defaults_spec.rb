# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Access::RoleDefaults do
  describe '.levels_for' do
    it 'starts a Super User at the top of the business modules, without the ones a developer keeps' do
      levels = described_class.levels_for('super_user')

      expect(levels.values_at('candidates', 'settings', 'backups')).to eq(%w[manage manage read])
      expect(levels['bulk_document_approval']).to eq('write')
      expect(levels.keys).not_to include('calls_and_sms', 'contact_sms', 'global_announcements', 'audit_log',
                                         'reference_data', 'system_logs', 'developer_tools')
    end

    it 'starts a Business Unit Admin on its own work at write, without settings or global announcements' do
      levels = described_class.levels_for('business_unit_admin')

      expect(levels.values_at('documents', 'document_approval', 'payments')).to eq(%w[write write read])
      expect(levels).not_to have_key('bulk_document_approval')
      expect(levels.values_at('contact_sms', 'audit_log')).to eq(%w[write read])
      expect(levels.keys).not_to include('settings', 'global_announcements', 'workflow_corrections', 'calls_and_sms')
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
      expect(levels['bulk_stage_updates']).to eq('write')
      expect(levels['bulk_document_approval']).to eq('write')
    end

    it 'keeps bulk stage updates with the developer until one hands it on' do
      %w[super_user business_unit_admin executive].each do |role_code|
        expect(described_class.levels_for(role_code)).not_to have_key('bulk_stage_updates')
      end
    end

    it 'keeps changing staff passwords with the developer until one hands it on' do
      expect(described_class.levels_for('developer')['staff_passwords']).to eq('write')
      %w[super_user business_unit_admin executive].each do |role_code|
        expect(described_class.levels_for(role_code)).not_to have_key('staff_passwords')
      end
    end

    it 'lets Super Users edit training videos, and others only once someone hands it on' do
      expect(described_class.levels_for('super_user')['training_videos']).to eq('manage')
      %w[business_unit_admin executive].each do |role_code|
        expect(described_class.levels_for(role_code)).not_to have_key('training_videos')
      end
    end

    it 'gives a role it does not know nothing' do
      expect(described_class.levels_for('visitor')).to eq({})
      expect(described_class.levels_for('hr')).to eq({})
    end
  end
end
