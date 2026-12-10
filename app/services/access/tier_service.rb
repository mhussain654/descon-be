# frozen_string_literal: true

module Access
  # Adds a staff tier or changes one from the developer's access control page:
  # its names, rank, scope kind and whether it is in use. The developer tier
  # stays as it is, every other tier ranks below it and no two active tiers
  # share a rank (rank decides who manages whom). A tier still held by active
  # staff cannot be switched off. Each change is audited.
  class TierService < ApplicationService
    EDITABLE = %w[name_en name_ur rank scope_kind active].freeze

    # `role`: the tier to change, or nil to add one (`attributes` then also needs `code`).
    def initialize(actor:, request_id:, attributes:, role: nil)
      @actor = actor
      @request_id = request_id
      @attributes = attributes.to_h.stringify_keys
      @role = role
    end

    def call
      Role.transaction do
        role = @role ? Role.lock.find(@role.id) : new_role
        before = role.new_record? ? nil : snapshot(role)
        role.assign_attributes(@attributes.slice(*EDITABLE))
        check!(role)
        role.save!
        audit!(role, before)
        role
      end
    end

    private

    def new_role
      Role.new(code: @attributes['code'].to_s.strip.downcase, system_defined: false, active: true,
               scope_kind: 'campaigns')
    end

    def check!(role)
      raise ValidationError.new(field: 'tier', message: I18n.t('api.errors.developer_tier_locked')) if developer?(role)

      check_rank!(role)
      check_name!(role)
      check_still_used!(role)
    end

    def developer?(role) = role.code == Role::DEVELOPER || role.code_was == Role::DEVELOPER

    def check_rank!(role)
      unless below_developer?(role)
        raise ValidationError.new(field: 'tier.rank',
                                  message: I18n.t('api.errors.validation_failed'))
      end
      return unless role.active? && Role.active.where(rank: role.rank).where.not(id: role.id).exists?

      raise ValidationError.new(field: 'tier.rank', message: I18n.t('api.errors.rank_taken'))
    end

    # Every tier but the developer's ranks from 1 to just under the developer tier.
    def below_developer?(role)
      ceiling = Role.find_by(code: Role::DEVELOPER)&.rank.to_i
      role.rank.is_a?(Integer) && role.rank.between?(1, ceiling - 1)
    end

    def check_name!(role)
      return unless role.new_record? && role.name_en.blank?

      raise ValidationError.new(field: 'tier.name_en', message: I18n.t('api.errors.validation_failed'))
    end

    def check_still_used!(role)
      return if role.active? || !role.active_was
      return unless User.where(role: role.code).where.not(staff_state: 'suspended').exists?

      raise ValidationError.new(field: 'tier.active', message: I18n.t('api.errors.tier_in_use'))
    end

    def snapshot(role) = role.attributes.slice(*EDITABLE)

    def audit!(role, before)
      after = snapshot(role)
      return if before == after

      AuditTrail.record!(actor: @actor, entity: role, request_id: @request_id,
                         action_code: before ? 'staff_tier_changed' : 'staff_tier_created',
                         changes: { before: before&.reject { |key, value| after[key] == value },
                                    after: before ? after.reject { |key, value| before[key] == value } : after })
    end
  end
end
