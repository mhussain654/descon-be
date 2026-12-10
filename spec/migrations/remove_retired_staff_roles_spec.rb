# frozen_string_literal: true

require 'rails_helper'
require Rails.root.join('db/migrate/20261210120000_remove_retired_staff_roles')

RSpec.describe RemoveRetiredStaffRoles do
  subject(:migration) { described_class.new }

  let(:retired_codes) { described_class::RETIRED_CODES }

  # Starts from the database as it was before: the old roles switched off, with
  # a permission and a level each. The example's transaction puts everything back.
  before do
    ensure_staff_authorization_reference_data!
    ActiveRecord::Migration.suppress_messages { migration.down }
    access_module = AccessModule.find_by!(code: 'candidates')
    permission = create(:permission)
    Role.where(code: retired_codes).find_each do |role|
      RoleModuleLevel.create!(role:, access_module:, level: 'read')
      RolePermission.create!(role:, permission:)
    end
  end

  after { User.reset_column_information }

  def run_up
    ActiveRecord::Migration.suppress_messages { migration.up }
    User.reset_column_information
  end

  describe '#up' do
    it 'removes the old roles with their permissions and levels, keeping the four tiers' do
      retired_ids = Role.where(code: retired_codes).pluck(:id)

      run_up

      expect(Role.where(code: retired_codes)).to be_empty
      expect(RoleModuleLevel.where(role_id: retired_ids)).to be_empty
      expect(RolePermission.where(role_id: retired_ids)).to be_empty
      expect(Role.pluck(:code)).to include(*Role::SYSTEM_ROLES.pluck(:code))
    end

    it 'makes new staff Executives by default' do
      run_up

      expect(User.new.role).to eq(Role::EXECUTIVE)
    end

    it 'refuses while someone still holds an old role' do
      create(:user, role: 'hr')

      expect { run_up }.to raise_error(/1 staff still hold a retired role/)
      expect(Role.where(code: 'hr')).to exist
    end
  end

  describe '#down' do
    it 'brings the old roles back switched off and outside the hierarchy' do
      run_up
      ActiveRecord::Migration.suppress_messages { migration.down }

      expect(Role.where(code: retired_codes).pluck(:active, :rank).uniq).to eq([[false, 0]])
    end
  end
end
