# frozen_string_literal: true

module Users
  module ProfilePhotos
    # Removes the signed-in staff member's photo; repeated removal is a safe no-op.
    class RemoveService < ApplicationService
      def initialize(user:, request_id:)
        @user = user
        @request_id = request_id
      end

      def call
        return @user unless @user.profile_photo.attached?

        User.transaction do
          @user.profile_photo.purge_later
          AuditEvent.create!(
            actor: @user, entity_type: 'User', entity_id: @user.id, action_code: 'staff_profile_photo_removed',
            request_id: @request_id, metadata: { user_public_id: @user.public_id }, occurred_at: Time.current
          )
        end
        @user
      end
    end
  end
end
