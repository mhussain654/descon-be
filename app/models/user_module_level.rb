# frozen_string_literal: true

# A staff member's own level on one access module, replacing their role's
# default for it. Level none takes the module away from them. Records who set
# it, so access handed down the hierarchy can be traced and taken back.
class UserModuleLevel < ApplicationRecord
  belongs_to :user
  belongs_to :access_module
  belongs_to :granted_by, class_name: 'User', optional: true

  validates :access_module_id, uniqueness: { scope: :user_id }
  validates :level, inclusion: { in: Access::Level::ORDER }
  validate :level_offered_by_module

  private

  def level_offered_by_module
    return if level == Access::Level::NONE || access_module.nil? || access_module.allows?(level)

    errors.add(:level, :inclusion)
  end
end
