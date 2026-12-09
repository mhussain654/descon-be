# frozen_string_literal: true

require 'rails_helper'
require Rails.root.join('db/migrate/20261209120100_add_staff_access_modules')

RSpec.describe AddStaffAccessModules do
  subject(:migration) { described_class.new }

  # The roles it was written for; the tier move (MoveStaffToTierRoles) later
  # retired all but developer.
  let(:old_role_codes) { %w[developer admin mps hr finance management] }

  around do |example|
    ActiveRecord::Migration.suppress_messages do
      ensure_staff_authorization_reference_data!
      old_role_codes.each { |code| Role.find_or_create_by!(code:) }
      migration.down
      # The developer keeps developer_tools, a later module this down leaves.
      RoleModuleLevel.joins(:role).where(roles: { code: old_role_codes }).delete_all
      example.run
    end
  end

  def own_modules = AccessModule.where(code: described_class::MODULES.keys.map(&:to_s))

  def expected_levels(role_code)
    described_class::ROLE_LEVELS.fetch(role_code.to_sym).flat_map do |level, module_codes|
      module_codes.map { |module_code| [module_code, level.to_s] }
    end.to_h
  end

  def levels_of(role_code)
    RoleModuleLevel.joins(:role, :access_module).where(roles: { code: role_code })
                   .pluck('access_modules.code', :level).to_h
  end

  describe '#up' do
    it 'adds every system module with the levels it offers' do
      migration.up

      expect(own_modules.order(:position).pluck(:code, :allowed_levels))
        .to eq(described_class::MODULES.map { |code, allowed_levels| [code.to_s, allowed_levels] })
    end

    it 'gives each role it knows its starting levels' do
      migration.up

      old_role_codes.each { |code| expect(levels_of(code)).to eq(expected_levels(code)), "levels differ for #{code}" }
      expect(levels_of('finance')).to include('payments' => 'write', 'candidates' => 'read')
      expect(levels_of('hr')).not_to include('calls_and_sms', 'payments')
    end

    it 'leaves a role that already has levels as it is' do
      migration.up
      RoleModuleLevel.joins(:role).where(roles: { code: 'hr' }).where.not(level: 'read').delete_all
      kept = levels_of('hr')

      migration.up

      expect(levels_of('hr')).to eq(kept)
    end
  end

  describe '#down' do
    it 'removes the modules and every level on them' do
      migration.up
      create(:user_module_level, access_module: AccessModule.find_by!(code: 'documents'))

      migration.down

      expect(own_modules.count).to eq(0)
      expect(RoleModuleLevel.where(access_module_id: own_modules.select(:id)).count).to eq(0)
      expect(UserModuleLevel.count).to eq(0)
    end
  end
end
