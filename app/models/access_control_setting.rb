# frozen_string_literal: true

# The single developer-editable row holding the staff access rules
# (docs/staff-access-control-plan.md): whether lowering someone also lowers
# what they handed on (Access::CascadeRemoval), and how many active Super
# Users must always remain. #current is the only supported way to obtain it.
class AccessControlSetting < ApplicationRecord
  MIN_ACTIVE_SUPER_USERS_RANGE = (1..20)

  belongs_to :updated_by, class_name: 'User', optional: true

  validates :singleton_guard, inclusion: { in: [true] }
  validates :cascade_removal, inclusion: { in: [true, false] }
  validates :min_active_super_users, numericality: { only_integer: true, in: MIN_ACTIVE_SUPER_USERS_RANGE }

  before_destroy :raise_readonly_record

  # Returns the singleton row, creating it with the defaults on first access.
  # A concurrent first access loses the unique-index race and reads the winner's row.
  def self.current
    first || create!(singleton_guard: true)
  rescue ActiveRecord::RecordNotUnique
    first!
  end

  private

  def raise_readonly_record
    raise ActiveRecord::ReadOnlyRecord, "#{self.class.name} is a singleton and cannot be destroyed"
  end
end
