# frozen_string_literal: true

module Users
  # A staff member changing their own profile: their name (recorded in the audit
  # log, since it is how their actions are shown) and their working campaign.
  class ProfileUpdateService < ApplicationService
    def initialize(user:, attributes:, request_id:)
      @user = user
      @attributes = attributes
      @request_id = request_id
    end

    def call
      require_name! if @attributes.key?(:name)

      User.transaction do
        previous_name = @user.name
        @user.update!(@attributes)
        audit_rename!(previous_name) if previous_name != @user.name
      end
      @user
    end

    private

    def require_name!
      return if @attributes[:name].to_s.squish.present?

      raise ValidationError.new(field: 'profile.name', message: I18n.t('api.errors.staff_name_required'))
    end

    def audit_rename!(previous_name)
      AuditLogger.call(action_code: 'staff_user_renamed', actor: @user, target: @user, request_id: @request_id,
                       changes: { before: { name: previous_name }, after: { name: @user.name } })
    end
  end
end
