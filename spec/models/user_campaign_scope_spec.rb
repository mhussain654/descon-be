# frozen_string_literal: true

require 'rails_helper'

RSpec.describe UserCampaignScope, type: :model do
  subject(:user_campaign_scope) { create(:user_campaign_scope) }

  it { is_expected.to belong_to(:user) }
  it { is_expected.to belong_to(:campaign) }
  it { is_expected.to belong_to(:granted_by).class_name('User').optional }
  it { is_expected.to validate_uniqueness_of(:campaign_id).scoped_to(:user_id) }
end
