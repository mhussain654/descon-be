# frozen_string_literal: true

# A role's default level on one access module. A role without a row for a
# module starts its users with no access to it.
class RoleModuleLevel < ApplicationRecord
  belongs_to :role
  belongs_to :access_module

  validates :access_module_id, uniqueness: { scope: :role_id }
  validates :level, inclusion: { in: Access::Level::GRANTABLE }
  validate :level_offered_by_module

  private

  def level_offered_by_module
    return if access_module.nil? || access_module.allows?(level)

    errors.add(:level, :inclusion)
  end
end
