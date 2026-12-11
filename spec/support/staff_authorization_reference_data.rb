# frozen_string_literal: true

# The tier roles and access modules, with each role at its default levels
# (Access::RoleDefaults), as a fresh database is seeded. Plus helpers that
# grant or take away the module level behind one permission code
# (Access::PermissionMap), for examples about a single permission.
module StaffAuthorizationReferenceData
  def ensure_staff_authorization_reference_data!
    ensure_system_roles!
    ensure_access_modules!
    ensure_role_levels!
  end

  # Raises the role to the level behind the permission code, if it is lower.
  def grant_permission!(role_code, permission_code)
    access_module, level = module_and_level(permission_code)
    role_level = RoleModuleLevel.find_or_initialize_by(role: Role.find_by!(code: role_code), access_module:)
    return if role_level.persisted? && Access::Level.rank(role_level.level) >= Access::Level.rank(level)

    role_level.update!(level:)
  end

  # Lowers the role to just below the level behind the permission code, which
  # also takes away the other codes that need that level or higher.
  def revoke_permission!(role_code, permission_code)
    access_module, level = module_and_level(permission_code)
    role_level = RoleModuleLevel.find_by(role: Role.find_by!(code: role_code), access_module:)
    return unless role_level && Access::Level.rank(role_level.level) >= Access::Level.rank(level)

    lower = level_below(access_module, level)
    lower == Access::Level::NONE ? role_level.destroy! : role_level.update!(level: lower)
  end

  # A staff member who holds the module behind the permission code just below
  # the level it needs, so that code (and those above it) is out of reach.
  def create_staff_without(permission_code, persona = 'hr', **attributes)
    user = create_staff_persona(persona, **attributes)
    access_module, level = module_and_level(permission_code)
    UserModuleLevel.find_or_initialize_by(user:, access_module:).update!(level: level_below(access_module, level))
    user.reload
  end

  # Switches off the module behind the permission code, for everyone.
  def deactivate_module_for!(permission_code)
    module_and_level(permission_code).first.update!(active: false)
  end

  # A staff member as one of the old job roles now sits on a tier
  # (MoveStaffToTierRoles): hr an Executive, finance an Executive on payments,
  # mps a Business Unit Admin, management a read-only one, admin a Super User.
  STAFF_PERSONAS = {
    'developer' => [{ role: 'developer' }], 'admin' => [{ role: 'super_user' }],
    'mps' => [{ role: 'business_unit_admin' }], 'hr' => [{ role: 'executive' }],
    'finance' => [:finance, {}], 'management' => [:management, {}]
  }.freeze

  def create_staff_persona(persona, **attributes)
    *traits, defaults = STAFF_PERSONAS.fetch(persona.to_s)
    create(:user, *traits, **defaults, **attributes)
  end

  private

  def level_below(access_module, level)
    access_module.allowed_levels.select { |allowed| Access::Level.rank(allowed) < Access::Level.rank(level) }
                 .max_by { |allowed| Access::Level.rank(allowed) } || Access::Level::NONE
  end

  def module_and_level(permission_code)
    module_code, level = Access::PermissionMap.module_level_for(permission_code) ||
                         raise(ArgumentError, "unknown permission code #{permission_code}")
    [AccessModule.find_by!(code: module_code), level]
  end

  def ensure_system_roles!
    Role::SYSTEM_ROLES.each do |attributes|
      role = Role.find_or_initialize_by(code: attributes.fetch(:code))
      role.update!(attributes.slice(:rank, :scope_kind).merge(system_defined: true, active: true))
    end
  end

  def ensure_access_modules!
    AccessModule::SYSTEM_MODULES.each_with_index do |definition, index|
      access_module = AccessModule.find_or_initialize_by(code: definition.fetch(:code))
      access_module.update!(position: index + 1, allowed_levels: definition.fetch(:allowed_levels),
                            active: true, system_defined: true)
    end
  end

  # Every system role exactly at its defaults, whatever an earlier run left.
  def ensure_role_levels!
    modules = AccessModule.pluck(:code, :id).to_h
    Role::SYSTEM_ROLES.each do |attributes|
      role = Role.find_by!(code: attributes.fetch(:code))
      reset_role_levels!(role, Access::RoleDefaults.levels_for(role.code).transform_keys { |code| modules.fetch(code) })
    end
  end

  def reset_role_levels!(role, level_by_module_id)
    role.module_levels.where.not(access_module_id: level_by_module_id.keys).delete_all
    level_by_module_id.each do |access_module_id, level|
      RoleModuleLevel.find_or_initialize_by(role:, access_module_id:).update!(level:)
    end
  end
end

RSpec.configure do |config|
  config.include StaffAuthorizationReferenceData
end
