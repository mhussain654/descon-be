# frozen_string_literal: true

require 'rails_helper'
require Rails.root.join('db/migrate/20261212130000_split_training_videos_access_module')

RSpec.describe SplitTrainingVideosAccessModule do
  subject(:migration) { described_class.new }

  let(:settings) { AccessModule.find_by!(code: 'settings') }
  let(:developer) { create(:user, role: Role::DEVELOPER) }

  before do
    ensure_staff_authorization_reference_data!
    ActiveRecord::Migration.suppress_messages { migration.down }
  end

  def run_up = ActiveRecord::Migration.suppress_messages { migration.up }

  def videos_module = AccessModule.find_by(code: 'training_videos')

  def give_settings(user, level)
    UserModuleLevel.create!(user:, access_module: settings, level:, granted_by: developer)
  end

  it 'adds the module straight after Settings, keeping positions unique' do
    run_up

    expect(videos_module).to have_attributes(position: settings.reload.position + 1, allowed_levels: %w[write manage],
                                             active: true, system_defined: true)
    positions = AccessModule.pluck(:position)
    expect(positions).to eq(positions.uniq)
    expect(Permission.where(code: 'edit_training_videos').count).to eq(1)
  end

  it 'keeps everyone’s access: who had settings manages videos, who was refused settings stays refused' do
    given = create(:user, role: Role::EXECUTIVE)
    refused = create(:user, role: Role::SUPER_USER)
    give_settings(given, 'manage')
    give_settings(refused, 'none')
    super_user = create(:user, role: Role::SUPER_USER)
    executive = create(:user, role: Role::EXECUTIVE)

    run_up

    allowed = [given, refused, super_user, executive, developer].map do |user|
      User.find(user.id).permission?('manage_training_settings')
    end
    expect(allowed).to eq([true, false, true, false, true])
  end

  it 'changes nothing when run again, and removes everything on the way down' do
    give_settings(create(:user, role: Role::EXECUTIVE), 'manage')
    run_up

    expect { run_up }.not_to(change do
      [AccessModule.order(:id).pluck(:code, :position), RoleModuleLevel.count, UserModuleLevel.count, Permission.count]
    end)

    ActiveRecord::Migration.suppress_messages { migration.down }
    expect(videos_module).to be_nil
    expect(Permission.where(code: 'edit_training_videos')).to be_empty
  end
end
