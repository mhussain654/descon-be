# frozen_string_literal: true

module Access
  # The starting module levels for each system role: the tier defaults in
  # AccessModule::SYSTEM_MODULES, and for developer the highest level every
  # module offers. Used to seed a role that has no levels yet; after that a
  # developer edits them.
  module RoleDefaults
    module_function

    # { module_code => level } for the role, leaving out modules it starts without.
    def levels_for(role_code)
      AccessModule::SYSTEM_MODULES.each_with_object({}) do |access_module, levels|
        level = level_for(role_code.to_s, access_module)
        levels[access_module.fetch(:code)] = level unless level == Level::NONE
      end
    end

    def level_for(role_code, access_module)
      allowed_levels = access_module.fetch(:allowed_levels)
      return Level.capped(Level::MANAGE, allowed_levels:) if role_code == Role::DEVELOPER

      Level.capped(access_module.fetch(:defaults).fetch(role_code.to_sym, Level::NONE), allowed_levels:)
    end
  end
end
