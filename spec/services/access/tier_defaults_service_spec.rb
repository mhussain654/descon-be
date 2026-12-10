# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Access::TierDefaultsService do
  before { ensure_staff_authorization_reference_data! }

  def developer = @developer ||= create(:user, role: 'developer')
  def tier(code) = Role.find_by!(code:)

  def default_of(code, module_code)
    tier(code).module_levels.joins(:access_module).find_by(access_modules: { code: module_code })&.level
  end

  def set(code, levels) = described_class.call(actor: developer, role: tier(code), levels:, request_id: 'request-1')

  it 'sets, changes and clears defaults, auditing each change' do
    set('executive', 'payments' => 'read', 'reports' => nil, 'documents' => 'none')

    expect(default_of('executive', 'payments')).to eq('read')
    expect(default_of('executive', 'reports')).to be_nil
    expect(default_of('executive', 'documents')).to be_nil
    expect(AuditEvent.where(action_code: 'role_default_level_changed').count).to eq(3)
    payments_event = AuditEvent.where(action_code: 'role_default_level_changed')
                               .find { |event| event.metadata.dig('after', 'module') == 'payments' }
    expect(payments_event.metadata).to include('code' => 'executive',
                                               'after' => {
                                                 'module' => 'payments', 'level' => 'read'
                                               })
  end

  it 'records nothing for an unchanged default' do
    set('executive', 'reports' => 'read')

    expect(AuditEvent.where(action_code: 'role_default_level_changed')).to be_empty
  end

  it 'refuses an unknown module or a level the module does not offer' do
    expect { set('executive', 'nope' => 'read') }
      .to raise_error(ValidationError) { |error| expect(error.field).to eq('defaults.nope') }
    expect { set('executive', 'audit_log' => 'write') }
      .to raise_error(ValidationError) { |error| expect(error.field).to eq('defaults.audit_log') }
    expect(default_of('executive', 'audit_log')).to be_nil
  end

  it 'keeps the developer tier at manage' do
    expect { set('developer', 'payments' => 'read') }
      .to raise_error(ValidationError, I18n.t('api.errors.developer_tier_locked'))
  end

  it 'lowers, with the tier’s default, what its staff handed on' do
    admin = create(:user, role: 'business_unit_admin')
    executive = create(:user, role: 'executive')
    grant = executive.module_levels.create!(access_module: AccessModule.find_by!(code: 'documents'), level: 'write',
                                            granted_by: admin)

    set('business_unit_admin', 'documents' => 'read')

    expect(grant.reload.level).to eq('read')
  end
end
