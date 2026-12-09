# frozen_string_literal: true

require 'rails_helper'

RSpec.describe UserCountryScope, type: :model do
  subject(:user_country_scope) { create(:user_country_scope) }

  it { is_expected.to belong_to(:user) }
  it { is_expected.to belong_to(:country) }
  it { is_expected.to belong_to(:granted_by).class_name('User').optional }
  it { is_expected.to validate_uniqueness_of(:country_id).scoped_to(:user_id) }
end
