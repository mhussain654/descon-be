# frozen_string_literal: true

module Api
  module V1
    module Users
      # Lets staff holding `change_staff_passwords` set a new password for another staff member.
      class PasswordsController < ProtectedStaffController
        def update
          authorize target_user, :change_password?

          ::Users::PasswordChangeService.call(
            actor: current_user, user: target_user, password: password_params[:password],
            password_confirmation: password_params[:password_confirmation], request_id: request.request_id
          )
          render_success(data: { user: ::Users::SummarySerializer.new(target_user).as_json,
                                 message: t('api.users.password_changed') })
        end

        private

        def password_params = params.expect(user: %i[password password_confirmation])

        # Only accounts at or below the staff member's own level (UserPolicy::Scope).
        def target_user
          @target_user ||= policy_scope(User).find_by!(public_id: params.expect(:user_id))
        end
      end
    end
  end
end
