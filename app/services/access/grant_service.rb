# frozen_string_literal: true

module Access
  # Changes one staff member's access from the Team access page: their own
  # level on some modules (nil puts a module back to their tier's default) and
  # the countries or campaigns they cover. Applies the delegation rules
  # (Access::Delegation) and audits every change, all or nothing.
  #
  # Countries and campaigns are the full set wanted from those the actor may
  # give; any the person holds outside that set are kept as they are.
  class GrantService < ApplicationService
    # `changes`: `levels` ({ module_code => level or nil }), and optionally
    # `country_codes` and `campaign_ids` (nil leaves that set as it is).
    def initialize(actor:, user:, request_id:, changes:)
      @actor = actor
      @user = user
      @request_id = request_id
      @levels = changes.fetch(:levels, {}).to_h.transform_keys(&:to_s)
      @country_codes = changes[:country_codes]
      @campaign_ids = changes[:campaign_ids]
    end

    def call
      raise ForbiddenError unless delegation.manages?(@user)

      User.transaction do
        @user.lock!
        @levels.each { |module_code, level| set_level!(module_code, level) }
        replace_countries!(@country_codes) unless @country_codes.nil?
        replace_campaigns!(@campaign_ids) unless @campaign_ids.nil?
      end
      @user.reload
    end

    private

    def delegation = @delegation ||= Delegation.new(@actor)

    def set_level!(module_code, level)
      access_module = grantable_module!(module_code)
      record = @user.module_levels.find_by(access_module:)
      before = record&.level
      after = level.presence
      return if before == after

      validate_level!(access_module, after)
      after.nil? ? record.destroy! : save_level!(record, access_module, after)
      audit!('staff_access_level_changed', before: { module: module_code, level: before },
                                           after: { module: module_code, level: after })
    end

    def grantable_module!(module_code)
      access_module = AccessModule.active.find_by(code: module_code) || raise(unknown(module_code))
      return access_module if delegation.grants_level_on?(module_code)

      raise ForbiddenError.new(message: I18n.t('api.errors.access_level_not_grantable'))
    end

    def validate_level!(access_module, level)
      return if level.nil? || level == Level::NONE || access_module.allows?(level)

      raise ValidationError.new(field: "access.levels.#{access_module.code}",
                                message: I18n.t('api.errors.validation_failed'))
    end

    def save_level!(record, access_module, level)
      record ||= @user.module_levels.build(access_module:)
      record.update!(level:, granted_by: @actor)
    end

    def unknown(module_code)
      ValidationError.new(field: "access.levels.#{module_code}", message: I18n.t('api.errors.validation_failed'))
    end

    def replace_countries!(codes)
      require_scope_kind!('countries', field: 'access.country_codes')
      wanted = pick(delegation.grantable_countries, :code, codes.map { |code| code.to_s.strip.downcase },
                    field: 'access.country_codes')
      replace_scope!(@user.country_scopes, :country, wanted, delegation.grantable_countries)
    end

    def replace_campaigns!(public_ids)
      require_scope_kind!('campaigns', field: 'access.campaign_ids')
      wanted = pick(delegation.grantable_campaigns, :public_id, public_ids.map(&:to_s), field: 'access.campaign_ids')
      replace_scope!(@user.campaign_scopes, :campaign, wanted, delegation.grantable_campaigns)
    end

    # The records matching the values, all of them among those the actor may give.
    def pick(grantable, column, values, field:)
      found = grantable.where(column => values.uniq).to_a
      return found if found.size == values.uniq.size

      raise ValidationError.new(field:, message: I18n.t('api.errors.scope_not_grantable'))
    end

    def require_scope_kind!(kind, field:)
      return if @user.effective_access.scope_kind == kind

      raise ValidationError.new(field:, message: I18n.t('api.errors.scope_kind_mismatch'))
    end

    def replace_scope!(scopes, attribute, wanted, grantable)
      held = scopes.where("#{attribute}_id": grantable.select(:id)).includes(attribute).to_a
      held.reject { |scope| wanted.include?(scope.public_send(attribute)) }.each do |scope|
        scope.destroy!
        audit_scope!('staff_scope_removed', attribute, scope.public_send(attribute))
      end
      (wanted - held.map(&attribute)).each do |record|
        scopes.create!(attribute => record, granted_by: @actor)
        audit_scope!('staff_scope_granted', attribute, record)
      end
    end

    def audit_scope!(action_code, attribute, record)
      label, name = attribute == :country ? [record.code, record.name_en] : [record.public_id, record.name]
      audit!(action_code, after: { kind: attribute.to_s, value: label, name: })
    end

    def audit!(action_code, before: nil, after: nil)
      ::Users::AuditLogger.call(action_code:, actor: @actor, target: @user, request_id: @request_id,
                                changes: { before:, after: })
    end
  end
end
