# frozen_string_literal: true

module Access
  # What one staff member can do and where, under tiered access: their level on
  # each active module (their own level where set, else their role's default)
  # and the countries or campaigns their data is limited to. Loaded once and
  # memoised, so build one per request. An inactive account or role holds no
  # access at all.
  class EffectiveAccess
    def initialize(user)
      @user = user
    end

    # { module_code => level } for every active module the user holds. A stored
    # level the module no longer offers counts as the next lower one it does.
    def levels
      @levels ||= active? ? held_levels : {}
    end

    def level(module_code) = levels.fetch(module_code.to_s, Level::NONE)

    # The level the user's tier and own settings give them on the module, even
    # while their account is suspended: what a cascade measures their grants against.
    def standing_level(module_code) = (@standing_levels ||= held_levels).fetch(module_code.to_s, Level::NONE)

    # True if the user's level on the module reaches the given level and the
    # module offers it (a module without delete never grants delete).
    def at_least?(module_code, required_level)
      required = required_level.to_s
      return false unless Level::GRANTABLE.include?(required) && offered_levels(module_code).include?(required)

      Level.rank(level(module_code)) >= Level.rank(required)
    end

    # 'all', 'countries' or 'campaigns': the user's own, else their role's.
    def scope_kind = @user.scope_kind || @user.staff_role&.scope_kind || 'all'

    def all_countries? = scope_kind == 'all'

    def country_ids
      @country_ids ||= scope_kind == 'countries' ? @user.country_scopes.pluck(:country_id) : []
    end

    def campaign_ids
      @campaign_ids ||= scope_kind == 'campaigns' ? @user.campaign_scopes.pluck(:campaign_id) : []
    end

    private

    def active? = @user.authorization_active?

    def held_levels
      role_levels.merge(user_levels).each_with_object({}) do |(module_code, stored), held|
        level = Level.capped(stored, allowed_levels: offered_levels(module_code))
        held[module_code] = level unless level == Level::NONE
      end
    end

    def role_levels
      RoleModuleLevel.joins(:access_module).merge(AccessModule.active)
                     .where(role_id: @user.staff_role&.id)
                     .pluck('access_modules.code', :level).to_h
    end

    def user_levels
      @user.module_levels.joins(:access_module).merge(AccessModule.active)
           .pluck('access_modules.code', :level).to_h
    end

    def offered_levels(module_code)
      @offered_levels ||= AccessModule.active.pluck(:code, :allowed_levels).to_h
      @offered_levels.fetch(module_code.to_s, [])
    end
  end
end
