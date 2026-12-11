# frozen_string_literal: true

module Access
  # Sets a tier's default level on some modules from the developer's access
  # control page ({ module_code => level }; nil or none clears it, so the
  # tier holds no access there). A lowered default lowers, while that rule is
  # on, what the tier's staff handed on (Access::CascadeRemoval). The
  # developer tier keeps every module at manage. Each change is audited.
  class TierDefaultsService < ApplicationService
    def initialize(actor:, role:, levels:, request_id:)
      @actor = actor
      @role = role
      @levels = levels.to_h.transform_keys(&:to_s)
      @request_id = request_id
    end

    def call
      raise ValidationError.new(field: 'tier', message: I18n.t('api.errors.developer_tier_locked')) if developer?

      Role.transaction do
        @role.lock!
        changed = @levels.filter_map { |module_code, level| set_default!(module_code, level) }
        cascade! if changed.any?
      end
      @role
    end

    private

    def developer? = @role.code == Role::DEVELOPER

    # Returns the module code when the default changed, else nil.
    def set_default!(module_code, requested)
      access_module = AccessModule.find_by(code: module_code) || raise(invalid(module_code))
      level = checked_level(access_module, requested)
      record = @role.module_levels.find_by(access_module:)
      before = record&.level
      return if before == level

      level.nil? ? record.destroy! : (record || @role.module_levels.build(access_module:)).update!(level:)
      AuditTrail.record!(actor: @actor, entity: @role, action_code: 'role_default_level_changed',
                         request_id: @request_id, changes: { before: { module: module_code, level: before },
                                                             after: { module: module_code, level: } })
      module_code
    end

    # nil for no access; otherwise a level the module offers.
    def checked_level(access_module, requested)
      level = requested.presence
      return if level.nil? || level == Level::NONE
      return level if access_module.allows?(level)

      raise invalid(access_module.code)
    end

    def cascade!
      CascadeRemoval.call(granters: User.where(role: @role.code).to_a, actor: @actor, request_id: @request_id)
    end

    def invalid(module_code)
      ValidationError.new(field: "defaults.#{module_code}", message: I18n.t('api.errors.validation_failed'))
    end
  end
end
