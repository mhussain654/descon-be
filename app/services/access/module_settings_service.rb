# frozen_string_literal: true

module Access
  # Changes which levels a module offers and whether it is in use, from the
  # developer's access control page. Taking a level away lowers anyone who
  # held it to the next level the module still offers, and, while that rule
  # is on, what they handed on (Access::CascadeRemoval). Developer tools stay
  # switched on, so a developer can always reach the switches. Audited.
  class ModuleSettingsService < ApplicationService
    EDITABLE = %w[allowed_levels active].freeze

    def initialize(actor:, access_module:, attributes:, request_id:)
      @actor = actor
      @access_module = access_module
      @attributes = attributes.to_h.stringify_keys.slice(*EDITABLE)
      @request_id = request_id
    end

    def call
      AccessModule.transaction do
        @access_module.lock!
        before = @access_module.attributes.slice(*EDITABLE)
        @access_module.assign_attributes(normalized)
        check_developer_tools!
        @access_module.save!
        record!(before)
        cascade! if (before['allowed_levels'] - @access_module.allowed_levels).any?
      end
      @access_module
    end

    private

    def normalized
      return @attributes unless @attributes.key?('allowed_levels')

      levels = Array(@attributes['allowed_levels']).map(&:to_s)
      raise invalid_levels if levels.empty? || (levels - Level::GRANTABLE).any?

      @attributes.merge('allowed_levels' => Level::GRANTABLE & levels)
    end

    def invalid_levels
      ValidationError.new(field: 'access_module.allowed_levels', message: I18n.t('api.errors.validation_failed'))
    end

    def check_developer_tools!
      return unless @access_module.code == 'developer_tools'
      return if @access_module.active? && @access_module.allows?(Level::MANAGE)

      raise ValidationError.new(field: 'access_module', message: I18n.t('api.errors.developer_tools_required'))
    end

    def record!(before)
      after = @access_module.attributes.slice(*EDITABLE)
      return if before == after

      AuditTrail.record!(actor: @actor, entity: @access_module, action_code: 'access_module_changed',
                         request_id: @request_id, changes: { before:, after: })
    end

    def cascade!
      granters = User.where(id: UserModuleLevel.where(access_module: @access_module).select(:granted_by_id)).to_a
      CascadeRemoval.call(granters:, actor: @actor, request_id: @request_id)
    end
  end
end
