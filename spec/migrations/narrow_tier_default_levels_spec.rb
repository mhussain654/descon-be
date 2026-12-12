# frozen_string_literal: true

require 'rails_helper'
require Rails.root.join('db/migrate/20261210150000_narrow_tier_default_levels')

RSpec.describe NarrowTierDefaultLevels do
  subject(:migration) { described_class.new }

  before do
    ensure_staff_authorization_reference_data!
    ActiveRecord::Migration.suppress_messages { migration.down }
  end

  def run(direction) = ActiveRecord::Migration.suppress_messages { migration.public_send(direction) }

  def levels(role_code)
    RoleModuleLevel.joins(:role, :access_module).where(roles: { code: role_code })
                   .pluck('access_modules.code', :level).to_h
  end

  it 'takes the dropped modules off each tier and leaves the rest' do
    expect(levels(Role::SUPER_USER)).to include('audit_log' => 'read', 'reference_data' => 'manage')

    run(:up)

    dropped = %w[calls_and_sms contact_sms global_announcements audit_log reference_data system_logs]
    expect(levels(Role::SUPER_USER).keys).not_to include(*dropped)
    expect(levels(Role::SUPER_USER)).to include('settings' => 'manage', 'backups' => 'read')
    expect(levels(Role::BUSINESS_UNIT_ADMIN)).not_to have_key('calls_and_sms')
    expect(levels(Role::BUSINESS_UNIT_ADMIN)).to include('contact_sms' => 'write', 'audit_log' => 'read')
  end

  it 'leaves a level set for one person' do
    super_user = create(:user, role: Role::SUPER_USER)
    UserModuleLevel.create!(user: super_user, access_module: AccessModule.find_by!(code: 'audit_log'), level: 'read')

    run(:up)

    expect(super_user.reload.permission?('view_audit_events')).to be(true)
  end

  it 'puts the old levels back on the way down' do
    run(:up)
    run(:down)

    expect(levels(Role::SUPER_USER)).to include('calls_and_sms' => 'manage', 'system_logs' => 'read')
    expect(levels(Role::BUSINESS_UNIT_ADMIN)).to include('calls_and_sms' => 'write')
  end
end
