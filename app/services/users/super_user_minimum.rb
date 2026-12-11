# frozen_string_literal: true

module Users
  # Access rule (docs/staff-access-control-plan.md): at least
  # AccessControlSetting#min_active_super_users Super Users stay active, so
  # demoting or suspending one is refused when it would leave fewer.
  module SuperUserMinimum
    module_function

    # `active_super_users`: every active Super User, locked by the caller.
    def ensure_kept!(active_super_users, leaving:, field:)
      minimum = AccessControlSetting.current.min_active_super_users
      return unless active_super_users.size <= minimum && active_super_users.map(&:id).include?(leaving.id)

      raise ValidationError.new(field:, message: I18n.t('api.errors.min_active_super_users', count: minimum))
    end
  end
end
