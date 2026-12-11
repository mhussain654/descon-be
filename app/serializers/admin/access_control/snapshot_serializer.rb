# frozen_string_literal: true

module Admin
  module AccessControl
    # Everything the developer's access control page shows: the tiers (highest
    # first, switched-off ones last), the modules in their order, each tier's
    # default level per module, and the access rules.
    class SnapshotSerializer
      def as_json(*)
        { tiers: tiers.map { |role| tier_json(role) },
          modules: modules.map { |access_module| module_json(access_module) },
          defaults: defaults_json, rules: rules_json }
      end

      private

      def tiers = @tiers ||= Role.order(active: :desc, rank: :desc, code: :asc).to_a
      def modules = @modules ||= AccessModule.order(:position).to_a

      def tier_json(role)
        { code: role.code, name: role.name_for, name_en: role.name_en, name_ur: role.name_ur, rank: role.rank,
          scope_kind: role.scope_kind, active: role.active, system_defined: role.system_defined,
          locked: role.code == Role::DEVELOPER, active_staff_count: staff_counts.fetch(role.code, 0) }
      end

      def module_json(access_module)
        { code: access_module.code, name: access_module.name_for, position: access_module.position,
          allowed_levels: access_module.allowed_levels, active: access_module.active,
          locked: access_module.code == 'developer_tools' }
      end

      # { tier_code => { module_code => level } }, only modules the tier holds.
      def defaults_json
        grid = tiers.to_h { |role| [role.code, {}] }
        RoleModuleLevel.includes(:role, :access_module).find_each do |default|
          grid[default.role.code][default.access_module.code] = default.level
        end
        grid
      end

      def rules_json
        setting = AccessControlSetting.current
        { cascade_removal: setting.cascade_removal, min_active_super_users: setting.min_active_super_users,
          active_super_users: User.where(role: Role::SUPER_USER, staff_state: 'active').count }
      end

      def staff_counts
        @staff_counts ||= User.where.not(staff_state: 'suspended').group(:role).count
      end
    end
  end
end
