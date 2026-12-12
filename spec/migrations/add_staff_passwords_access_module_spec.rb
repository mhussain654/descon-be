# frozen_string_literal: true

require 'rails_helper'
require Rails.root.join('db/migrate/20261212090000_add_staff_passwords_access_module')

RSpec.describe AddStaffPasswordsAccessModule do
  subject(:migration) { described_class.new }

  let(:staff_users) { AccessModule.find_by!(code: 'staff_users') }

  before do
    ensure_staff_authorization_reference_data!
    ActiveRecord::Migration.suppress_messages { migration.down }
  end

  def run_up = ActiveRecord::Migration.suppress_messages { migration.up }

  def passwords_module = AccessModule.find_by(code: 'staff_passwords')

  def role_levels
    RoleModuleLevel.where(access_module: passwords_module).joins(:role).pluck('roles.code', :level).to_h
  end

  it 'adds the module straight after Staff users, keeping positions unique' do
    run_up

    expect(passwords_module).to have_attributes(position: staff_users.reload.position + 1,
                                                allowed_levels: %w[write], active: true, system_defined: true)
    positions = AccessModule.pluck(:position)
    expect(positions).to eq(positions.uniq)
  end

  it 'adds the permission code' do
    run_up

    expect(Permission.where(code: 'change_staff_passwords').count).to eq(1)
  end

  it 'gives it to the developer role only, at write' do
    run_up

    expect(role_levels).to eq(Role::DEVELOPER => 'write')
  end

  it 'lets a developer change passwords, and nobody else' do
    developer = create(:user, role: Role::DEVELOPER)
    super_user = create(:user, role: Role::SUPER_USER)

    run_up

    expect(developer.reload.permission?('change_staff_passwords')).to be(true)
    expect(super_user.reload.permission?('change_staff_passwords')).to be(false)
  end

  it 'changes nothing when run again' do
    run_up

    expect { run_up }.not_to(change do
      [AccessModule.order(:id).pluck(:code, :position), RoleModuleLevel.count, Permission.count]
    end)
  end

  it 'removes the module, its levels and its permission code on the way down' do
    run_up
    UserModuleLevel.create!(user: create(:user, role: Role::EXECUTIVE), access_module: passwords_module, level: 'write',
                            granted_by: create(:user, role: Role::DEVELOPER))
    ActiveRecord::Migration.suppress_messages { migration.down }

    expect(passwords_module).to be_nil
    expect(Permission.where(code: 'change_staff_passwords')).to be_empty
  end
end
