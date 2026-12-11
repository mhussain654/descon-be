# frozen_string_literal: true

# A campaign whose candidates a staff member with the campaigns scope kind may
# work on.
class UserCampaignScope < ApplicationRecord
  belongs_to :user
  belongs_to :campaign
  belongs_to :granted_by, class_name: 'User', optional: true

  validates :campaign_id, uniqueness: { scope: :user_id }
end
