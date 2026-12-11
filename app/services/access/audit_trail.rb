# frozen_string_literal: true

module Access
  # Records one change on the developer's access control page (a tier, a tier
  # default, a module or a rule) in the audit trail, with the values before
  # and after and who made it.
  module AuditTrail
    module_function

    # `changes`: { before:, after: }.
    def record!(actor:, entity:, action_code:, request_id:, changes:)
      AuditEvent.create!(
        actor:, entity_type: entity.class.name, entity_id: entity.id, action_code:, request_id:,
        occurred_at: Time.current, metadata: { code: entity.try(:code), **changes.slice(:before, :after) }.compact
      )
    end
  end
end
