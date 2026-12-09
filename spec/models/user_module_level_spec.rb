# frozen_string_literal: true

require 'rails_helper'

RSpec.describe UserModuleLevel, type: :model do
  subject(:user_module_level) { create(:user_module_level) }

  it { is_expected.to belong_to(:user) }
  it { is_expected.to belong_to(:access_module) }
  it { is_expected.to belong_to(:granted_by).class_name('User').optional }
  it { is_expected.to validate_uniqueness_of(:access_module_id).scoped_to(:user_id) }

  it 'accepts none, which takes the module away from the user' do
    user_module_level.access_module.update!(allowed_levels: %w[read])
    user_module_level.level = 'none'

    expect(user_module_level).to be_valid
  end

  it 'refuses a level the module does not offer' do
    user_module_level.access_module.update!(allowed_levels: %w[read write])
    user_module_level.level = 'delete'

    expect(user_module_level).not_to be_valid
  end

  it 'refuses an unknown level' do
    user_module_level.level = 'approve'

    expect(user_module_level).not_to be_valid
  end
end
