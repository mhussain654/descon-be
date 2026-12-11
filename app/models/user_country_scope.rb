# frozen_string_literal: true

# A country (business unit) whose candidates a staff member with the
# countries scope kind may work on.
class UserCountryScope < ApplicationRecord
  belongs_to :user
  belongs_to :country
  belongs_to :granted_by, class_name: 'User', optional: true

  validates :country_id, uniqueness: { scope: :user_id }
end
