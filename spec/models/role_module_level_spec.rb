# frozen_string_literal: true

require 'rails_helper'

RSpec.describe RoleModuleLevel, type: :model do
  subject(:role_module_level) { create(:role_module_level) }

  it { is_expected.to belong_to(:role) }
  it { is_expected.to belong_to(:access_module) }
  it { is_expected.to validate_uniqueness_of(:access_module_id).scoped_to(:role_id) }

  it 'refuses none: a role without access simply has no row' do
    role_module_level.level = 'none'

    expect(role_module_level).not_to be_valid
  end

  it 'refuses a level the module does not offer' do
    role_module_level.access_module.update!(allowed_levels: %w[read])
    role_module_level.level = 'write'

    expect(role_module_level).not_to be_valid
    expect(role_module_level.errors[:level]).to be_present
  end
end
