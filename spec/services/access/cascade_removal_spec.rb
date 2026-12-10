# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Access::CascadeRemoval do
  before { ensure_staff_authorization_reference_data! }

  def payments = AccessModule.find_by!(code: 'payments')
  def actor = @actor ||= create(:user, role: 'developer')

  def give(user, level, by:, access_module: payments)
    user.module_levels.find_or_initialize_by(access_module:).tap { |record| record.update!(level:, granted_by: by) }
  end

  def run(*granters) = described_class.call(granters:, actor:, request_id: 'request-1')

  it 'lowers what someone handed on to their own level, on down the chain' do
    admin = create(:user, role: 'business_unit_admin')
    executive = create(:user, role: 'executive')
    other_executive = create(:user, role: 'executive')
    give(admin, 'write', by: actor)
    executive_grant = give(executive, 'manage', by: admin)
    chain_grant = give(other_executive, 'manage', by: executive)

    expect(run(admin)).to eq(2)
    expect(executive_grant.reload.level).to eq('write')
    expect(chain_grant.reload.level).to eq('write')
    event = AuditEvent.find_by!(entity_id: executive.id, action_code: 'staff_access_level_changed')
    expect(event).to have_attributes(reason_code: 'cascade_removal', actor_id: actor.id)
    expect(event.metadata).to include('before' => { 'module' => 'payments', 'level' => 'manage' },
                                      'after' => { 'module' => 'payments', 'level' => 'write' })
  end

  it 'leaves grants at or below the granter’s level alone' do
    admin = create(:user, role: 'business_unit_admin')
    grant = give(create(:user, role: 'executive'), 'read', by: admin)

    expect(run(admin)).to eq(0)
    expect(grant.reload.level).to eq('read')
  end

  it 'measures a suspended granter by their standing level, not their switched-off account' do
    super_user = create(:user, role: 'super_user')
    grant = give(create(:user, role: 'executive'), 'write', by: super_user)
    super_user.update!(staff_state: 'suspended', active: false)

    run(super_user)

    expect(grant.reload.level).to eq('write')
  end

  it 'leaves levels on a switched-off module for when it is switched back on' do
    admin = create(:user, role: 'business_unit_admin')
    grant = give(create(:user, role: 'executive'), 'manage', by: admin)
    payments.update!(active: false)

    run(admin)

    expect(grant.reload.level).to eq('manage')
  end

  it 'does nothing while the rule is off' do
    AccessControlSetting.current.update!(cascade_removal: false)
    admin = create(:user, role: 'business_unit_admin')
    grant = give(create(:user, role: 'executive'), 'manage', by: admin)

    expect(run(admin)).to eq(0)
    expect(grant.reload.level).to eq('manage')
  end
end
