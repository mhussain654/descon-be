# frozen_string_literal: true

module Access
  # Sets which kind of scope one staff member has (all, countries or
  # campaigns; nil for their tier's kind) and audits it. Developers only: the
  # caller checks that. Countries or campaigns of the other kind stay stored
  # but no longer count until the kind is switched back.
  class ScopeKindChange < ApplicationService
    def initialize(actor:, user:, scope_kind:, request_id:)
      @actor = actor
      @user = user
      @scope_kind = scope_kind
      @request_id = request_id
    end

    def call
      unless @scope_kind.nil? || Role::SCOPE_KINDS.include?(@scope_kind)
        raise ValidationError.new(field: 'access.scope_kind', message: I18n.t('api.errors.validation_failed'))
      end

      before = @user.scope_kind
      return if before == @scope_kind

      @user.update!(scope_kind: @scope_kind)
      @user.reload
      ::Users::AuditLogger.call(action_code: 'staff_scope_kind_changed', actor: @actor, target: @user,
                                request_id: @request_id,
                                changes: { before: { scope_kind: before }, after: { scope_kind: @scope_kind } })
    end
  end
end
