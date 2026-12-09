# frozen_string_literal: true

module Access
  # The ordered access levels a staff member can hold on a module. Each level
  # includes the ones before it: write includes read, manage includes
  # everything the module offers plus handing the module on to staff below.
  # Delete means archive; nothing is hard-deleted through it.
  module Level
    ORDER = %w[none read write delete manage].freeze
    NONE = 'none'
    MANAGE = 'manage'
    GRANTABLE = (ORDER - [NONE]).freeze

    module_function

    def rank(level) = ORDER.index(level.to_s) || 0

    # The highest of the allowed levels that is no higher than the cap, or
    # none: what a default turns into for a module that lacks that level.
    def capped(level, allowed_levels:, cap: MANAGE)
      ceiling = [rank(level), rank(cap)].min
      allowed_levels.select { |allowed| rank(allowed) <= ceiling }.max_by { |allowed| rank(allowed) } || NONE
    end
  end
end
