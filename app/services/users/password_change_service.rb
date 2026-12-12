# frozen_string_literal: true

module Users
  # Sets a new password for another staff member (UserPolicy#change_password?).
  # They are signed out everywhere and a lock from too many wrong passwords is
  # lifted, so the new password works at once. The password itself is never
  # logged or audited. Developer accounts stay console-only, and an invited
  # person sets their own password from the invitation.
  class PasswordChangeService < ApplicationService
    def initialize(actor:, user:, password:, password_confirmation:, request_id:)
      @actor = actor
      @user = user
      @password = password.to_s
      @password_confirmation = password_confirmation.to_s
      @request_id = request_id
    end

    def call
      User.transaction do
        @user.lock!
        ensure_changeable!
        change_password!
        SessionRevoker.call(user: @user)
        AuditLogger.call(action_code: 'staff_user_password_changed', actor: @actor, target: @user,
                         request_id: @request_id, changes: {})
      end
      @user
    end

    private

    def ensure_changeable!
      refuse!('api.errors.developer_account_not_manageable') if @user.role == Role::DEVELOPER
      refuse!('api.errors.staff_state_transition_invalid') if @user.invited?
      # Devise ignores a blank password on an existing account, which would look like success.
      raise ValidationError.new(field: 'password', message: I18n.t('errors.messages.blank')) if @password.blank?
    end

    def refuse!(message_key)
      raise ValidationError.new(field: 'user', message: I18n.t(message_key))
    end

    def change_password!
      @user.update!(password: @password, password_confirmation: @password_confirmation,
                    failed_attempts: 0, locked_at: nil)
    end
  end
end
