# frozen_string_literal: true

require 'rails_helper'
require Rails.root.join('db/migrate/20261210130000_lower_default_minimum_active_super_users')

RSpec.describe LowerDefaultMinimumActiveSuperUsers do
  subject(:migration) { described_class.new }

  before { ActiveRecord::Migration.suppress_messages { migration.down } }

  after { AccessControlSetting.reset_column_information }

  def run_up
    ActiveRecord::Migration.suppress_messages { migration.up }
    AccessControlSetting.reset_column_information
  end

  it 'starts the minimum at 1' do
    AccessControlSetting.reset_column_information
    setting = AccessControlSetting.current
    expect(setting.min_active_super_users).to eq(2)

    run_up

    expect(setting.reload.min_active_super_users).to eq(1)
    expect(AccessControlSetting.new.min_active_super_users).to eq(1)
  end

  it 'leaves a minimum a developer chose' do
    AccessControlSetting.reset_column_information
    developer = create(:user, role: Role::DEVELOPER)
    setting = AccessControlSetting.current
    setting.update!(min_active_super_users: 3, updated_by: developer)

    run_up

    expect(setting.reload.min_active_super_users).to eq(3)
  end
end
