# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Access::ModuleSettingsService do
  before { ensure_staff_authorization_reference_data! }

  def developer = @developer ||= create(:user, role: 'developer')
  def access_module(code) = AccessModule.find_by!(code:)

  def change(code, **attributes)
    described_class.call(actor: developer, access_module: access_module(code), attributes:, request_id: 'request-1')
  end

  it 'changes the levels a module offers, keeping their order, and audits it' do
    change('payments', allowed_levels: %w[manage read])

    expect(access_module('payments').allowed_levels).to eq(%w[read manage])
    event = AuditEvent.find_by!(action_code: 'access_module_changed')
    expect(event.metadata).to include('code' => 'payments',
                                      'before' => include('allowed_levels' => %w[read write manage]),
                                      'after' => include('allowed_levels' => %w[read manage]))
  end

  it 'switches a module off and on' do
    change('payments', active: false)
    expect(access_module('payments')).not_to be_active

    change('payments', active: true)
    expect(access_module('payments')).to be_active
  end

  it 'refuses no levels or an unknown one' do
    expect { change('payments', allowed_levels: []) }.to raise_error(ValidationError)
    expect { change('payments', allowed_levels: %w[read none]) }.to raise_error(ValidationError)
  end

  it 'keeps developer tools on, at manage' do
    expect { change('developer_tools', active: false) }
      .to raise_error(ValidationError, I18n.t('api.errors.developer_tools_required'))
    expect { change('developer_tools', allowed_levels: %w[read]) }.to raise_error(ValidationError)
  end

  it 'lowers what was handed on when a level is taken away' do
    admin = create(:user, role: 'business_unit_admin')
    payments = access_module('payments')
    admin.module_levels.create!(access_module: payments, level: 'write', granted_by: developer)
    grant = create(:user, role: 'executive').module_levels.create!(access_module: payments, level: 'write',
                                                                   granted_by: admin)

    change('payments', allowed_levels: %w[read manage])

    expect(grant.reload.level).to eq('read')
  end

  it 'records nothing when nothing changed' do
    change('payments', active: true)

    expect(AuditEvent.where(action_code: 'access_module_changed')).to be_empty
  end
end
