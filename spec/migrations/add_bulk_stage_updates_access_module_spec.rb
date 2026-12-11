# frozen_string_literal: true

require 'rails_helper'
require Rails.root.join('db/migrate/20261211120000_add_bulk_stage_updates_access_module')

RSpec.describe AddBulkStageUpdatesAccessModule do
  subject(:migration) { described_class.new }

  let(:workflow_status) { AccessModule.find_by!(code: 'workflow_status') }

  before do
    ensure_staff_authorization_reference_data!
    ActiveRecord::Migration.suppress_messages { migration.down }
  end

  def run_up = ActiveRecord::Migration.suppress_messages { migration.up }

  def bulk_module = AccessModule.find_by(code: 'bulk_stage_updates')

  def role_levels
    RoleModuleLevel.where(access_module: bulk_module).joins(:role).pluck('roles.code', :level).to_h
  end

  it 'adds the module straight after Workflow status, keeping positions unique' do
    run_up

    expect(bulk_module).to have_attributes(position: workflow_status.reload.position + 1,
                                           allowed_levels: %w[read write], active: true, system_defined: true)
    positions = AccessModule.pluck(:position)
    expect(positions).to eq(positions.uniq)
  end

  it 'adds both permission codes' do
    run_up

    expect(Permission.where(code: %w[view_bulk_stage_updates bulk_update_workflow_stage]).count).to eq(2)
  end

  it 'gives it to the developer role only, at write' do
    run_up

    expect(role_levels).to eq(Role::DEVELOPER => 'write')
  end

  it 'lets a developer use the page and run a batch, and nobody else' do
    developer = create(:user, role: Role::DEVELOPER)
    super_user = create(:user, role: Role::SUPER_USER)

    run_up

    expect(developer.reload.permission?('bulk_update_workflow_stage')).to be(true)
    expect(developer.permission?('view_bulk_stage_updates')).to be(true)
    expect(super_user.reload.permission?('view_bulk_stage_updates')).to be(false)
  end

  it 'changes nothing when run again' do
    run_up

    expect { run_up }.not_to(change do
      [AccessModule.order(:id).pluck(:code, :position), RoleModuleLevel.count, Permission.count]
    end)
  end

  it 'removes the module, its levels and its permission codes on the way down' do
    run_up
    UserModuleLevel.create!(user: create(:user, role: Role::EXECUTIVE), access_module: bulk_module, level: 'read',
                            granted_by: create(:user, role: Role::DEVELOPER))
    ActiveRecord::Migration.suppress_messages { migration.down }

    expect(bulk_module).to be_nil
    expect(Permission.where(code: %w[view_bulk_stage_updates bulk_update_workflow_stage])).to be_empty
  end
end
