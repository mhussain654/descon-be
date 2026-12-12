# frozen_string_literal: true

require 'rails_helper'
require Rails.root.join('db/migrate/20261210140000_split_contact_sms_and_backups_access_modules')

RSpec.describe SplitContactSmsAndBackupsAccessModules do
  subject(:migration) { described_class.new }

  let(:bulk_communications) { AccessModule.find_by!(code: 'bulk_communications') }
  let(:system_logs) { AccessModule.find_by!(code: 'system_logs') }
  let(:developer) { create(:user, role: Role::DEVELOPER) }

  before do
    ensure_staff_authorization_reference_data!
    ActiveRecord::Migration.suppress_messages { migration.down }
  end

  def run_up = ActiveRecord::Migration.suppress_messages { migration.up }

  def module_named(code) = AccessModule.find_by(code:)

  def role_levels(code)
    RoleModuleLevel.where(access_module: module_named(code)).joins(:role).pluck('roles.code', :level).to_h
  end

  def grant(user, access_module, level)
    UserModuleLevel.create!(user:, access_module:, level:, granted_by: developer)
  end

  it 'adds each module straight after the one it is split from' do
    run_up

    expect(module_named('contact_sms')).to have_attributes(position: bulk_communications.reload.position + 1,
                                                           allowed_levels: %w[write manage], system_defined: true)
    expect(module_named('backups')).to have_attributes(position: system_logs.reload.position + 1,
                                                       allowed_levels: %w[read], system_defined: true)
    positions = AccessModule.pluck(:position)
    expect(positions).to eq(positions.uniq)
  end

  it 'gives each role the level that granted the page, leaving the rest out' do
    executive = Role.find_by!(code: Role::EXECUTIVE)
    RoleModuleLevel.create!(role: executive, access_module: bulk_communications, level: 'read')
    RoleModuleLevel.create!(role: Role.find_by!(code: Role::SUPER_USER), access_module: system_logs, level: 'read')

    run_up

    expect(role_levels('contact_sms')).to include(Role::SUPER_USER => 'manage', Role::BUSINESS_UNIT_ADMIN => 'write')
    expect(role_levels('contact_sms')).not_to have_key(Role::EXECUTIVE)
    expect(role_levels('backups')).to include(Role::SUPER_USER => 'read', Role::DEVELOPER => 'read')
  end

  it 'keeps every person exactly where they were' do
    writer = create(:user, role: Role::EXECUTIVE)
    reader = create(:user, role: Role::BUSINESS_UNIT_ADMIN)
    grant(writer, bulk_communications, 'write')
    grant(reader, bulk_communications, 'read')
    grant(writer, system_logs, 'manage')
    grant(reader, system_logs, 'none')

    run_up

    expect(UserModuleLevel.find_by!(user: writer, access_module: module_named('contact_sms')))
      .to have_attributes(level: 'write', granted_by_id: developer.id)
    expect(UserModuleLevel.find_by!(user: reader, access_module: module_named('contact_sms')).level).to eq('none')
    expect(UserModuleLevel.find_by!(user: writer, access_module: module_named('backups')).level).to eq('read')
    expect(UserModuleLevel.find_by!(user: reader, access_module: module_named('backups')).level).to eq('none')
    expect(writer.reload.permission?('send_contact_sms')).to be(true)
    expect(writer.permission?('manage_backups')).to be(true)
    expect(reader.reload.permission?('send_contact_sms')).to be(false)
    expect(reader.permission?('manage_backups')).to be(false)
  end

  it 'changes nothing when run again' do
    run_up

    expect { run_up }.not_to(change { [AccessModule.order(:id).pluck(:code, :position), RoleModuleLevel.count] })
  end

  it 'removes both modules and their levels on the way down' do
    run_up
    grant(create(:user, role: Role::EXECUTIVE), module_named('backups'), 'read')
    ActiveRecord::Migration.suppress_messages { migration.down }

    expect(AccessModule.where(code: %w[contact_sms backups])).to be_empty
  end
end
