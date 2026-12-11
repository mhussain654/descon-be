# frozen_string_literal: true

module Access
  # Delegation rule 4 (docs/staff-access-control-plan.md): when someone's level
  # drops, the levels they gave to others drop with it, down to their new
  # level, and on down the chain. Runs only while the rule is switched on
  # (AccessControlSetting#cascade_removal). Each lowered level is audited as a
  # level change with the reason `cascade_removal`.
  class CascadeRemoval < ApplicationService
    def initialize(granters:, actor:, request_id:)
      @granters = Array(granters)
      @actor = actor
      @request_id = request_id
    end

    # Returns the number of levels lowered.
    def call
      return 0 unless AccessControlSetting.current.cascade_removal

      lowered = 0
      queue = @granters.dup
      seen = Set.new
      while (granter = queue.shift)
        next unless seen.add?(granter.id)

        lowered += lower_grants_of(granter) { |grantee| queue << grantee }
      end
      lowered
    end

    private

    # Levels on a switched-off module are left alone: switching it back on restores them.
    def lower_grants_of(granter)
      standing = EffectiveAccess.new(granter)
      grants_by(granter).sum do |grant|
        cap = standing.standing_level(grant.access_module.code)
        next 0 if Level.rank(grant.level) <= Level.rank(cap)

        lower!(grant, cap)
        yield grant.user
        1
      end
    end

    def grants_by(granter)
      UserModuleLevel.where(granted_by_id: granter.id).joins(:access_module).merge(AccessModule.active)
                     .includes(:access_module, :user)
    end

    def lower!(grant, cap)
      before = grant.level
      grant.update!(level: cap)
      Users::AuditLogger.call(
        action_code: 'staff_access_level_changed', reason_code: 'cascade_removal', actor: @actor,
        target: grant.user, request_id: @request_id,
        changes: { before: { module: grant.access_module.code, level: before },
                   after: { module: grant.access_module.code, level: cap } }
      )
    end
  end
end
