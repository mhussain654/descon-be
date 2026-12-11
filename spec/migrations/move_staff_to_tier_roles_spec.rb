# frozen_string_literal: true

require 'rails_helper'
require Rails.root.join('db/migrate/20261209120100_add_staff_access_modules')
require Rails.root.join('db/migrate/20261210090000_move_staff_to_tier_roles')

RSpec.describe MoveStaffToTierRoles do
  subject(:migration) { described_class.new }

  let(:old_role_codes) { described_class::MOVES.keys }

  # Starts from the database as it was before the move: the old roles with
  # their levels (AddStaffAccessModules) and one person on each, signed in.
  # The example's transaction puts everything back.
  let(:staff) { old_role_codes.index_with { |code| create(:user, role: code) } }
  let(:sessions) { staff.transform_values { |user| create(:session, user:) } }

  before do
    ensure_staff_authorization_reference_data!
    old_role_codes.each { |code| Role.find_or_create_by!(code:) }
    ActiveRecord::Migration.suppress_messages { AddStaffAccessModules.new.up }
    sessions
    ActiveRecord::Migration.suppress_messages { migration.down }
    Role.reset_column_information
  end

  after { Role.reset_column_information }

  def run_up
    ActiveRecord::Migration.suppress_messages { migration.up }
    Role.reset_column_information
  end

  def own_levels(user)
    user.module_levels.joins(:access_module).pluck('access_modules.code', :level).to_h
  end

  def role_levels(code)
    RoleModuleLevel.joins(:role, :access_module).where(roles: { code: }).pluck('access_modules.code', :level).to_h
  end

  describe '#up' do
    it 'moves everyone to the tier for their old role' do
      run_up

      expect(staff.transform_values { |user| user.reload.role }).to eq(described_class::MOVES)
    end

    it 'adds the tiers ranked under the developer, each starting with its source role levels' do
      run_up

      expect(Role.where(code: Role::SYSTEM_ROLES.map do |role|
        role.fetch(:code)
      end).order(rank: :desc).pluck(:code, :rank, :scope_kind))
        .to eq([['developer', 100, 'all'], ['super_user', 80, 'all'],
                ['business_unit_admin', 60, 'countries'], ['executive', 40, 'campaigns']])
      expect(role_levels('super_user')).to eq(role_levels('admin'))
      expect(role_levels('business_unit_admin')).to eq(role_levels('mps'))
      expect(role_levels('executive')).to eq(role_levels('hr'))
    end

    it 'keeps what finance and management staff could do as their own levels', :aggregate_failures do
      run_up

      expect(own_levels(staff.fetch('hr'))).to be_empty
      expect(own_levels(staff.fetch('admin'))).to be_empty
      expect(own_levels(staff.fetch('finance'))).to include('payments' => 'write', 'candidates' => 'read')
      expect(own_levels(staff.fetch('management'))).to include('candidates' => 'read', 'calls_and_sms' => 'none')
      expect(staff.fetch('finance').reload.permission?('manage_payments')).to be(true)
      expect(staff.fetch('finance').permission?('manage_candidates')).to be(false)
      expect(staff.fetch('management').reload.permission?('manage_candidates')).to be(false)
      expect(staff.fetch('management').permission?('view_candidates')).to be(true)
    end

    it 'signs everyone out and writes each move to the audit log' do
      run_up

      expect(sessions.values.map { |session| session.reload.revoked_at }).to all(be_present)
      moves = AuditEvent.where(reason_code: described_class::REASON)
      expect(moves.count).to eq(old_role_codes.size)
      expect(moves.find_by!(entity_id: staff.fetch('finance').id).metadata)
        .to include('before' => { 'role' => 'finance' }, 'after' => { 'role' => 'executive' })
    end

    it 'switches the old roles off and gives the developer developer tools' do
      run_up

      expect(Role.where(code: old_role_codes).pluck(:active)).to all(be(false))
      expect(role_levels('developer')).to include('developer_tools' => 'manage')
    end
  end

  describe '#down' do
    it 'puts everyone back on their old role, without the levels or audit entries the move added' do
      run_up
      ActiveRecord::Migration.suppress_messages { migration.down }
      Role.reset_column_information

      expect(staff.transform_values { |user| user.reload.role }).to eq(old_role_codes.index_with { |code| code })
      expect(UserModuleLevel.where(user: staff.values)).to be_empty
      expect(AuditEvent.where(reason_code: described_class::REASON)).to be_empty
      expect(Role.where(code: old_role_codes).pluck(:active)).to all(be(true))
      expect(Role.where(code: %w[super_user business_unit_admin executive])).to be_empty
      expect(AccessModule.find_by(code: 'developer_tools')).to be_nil
    end

    it 'moves someone given a tier after the move to the role that tier began from' do
      run_up
      newcomer = create(:user, role: 'business_unit_admin')
      ActiveRecord::Migration.suppress_messages { migration.down }

      expect(newcomer.reload.role).to eq('mps')
    end
  end
end
