# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Removes one contact from one group (developers only). The contact stays in
      # the contact book and in its other groups.
      class SmsContactGroupMembersController < ProtectedStaffController
        include AdminContactSmsHandling

        def destroy
          authorize_contact_sms
          group = contact_sms_scope(::SmsContactGroup).find_by!(public_id: params.expect(:sms_contact_group_id))
          contact = ::SmsContact.find_by!(public_id: params.expect(:id))
          group.memberships.find_by!(sms_contact: contact).destroy!
          group.touch # rubocop:disable Rails/SkipsModelValidations
          head :no_content
        end
      end
    end
  end
end
