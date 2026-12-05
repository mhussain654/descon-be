# frozen_string_literal: true

module Api
  module V1
    module Users
      # Lets an authenticated staff member replace or remove only their own profile photo.
      class ProfilePhotosController < ProtectedStaffController
        def update
          authorize current_user, :update_photo?
          ::Users::ProfilePhotos::UpdateService.call(
            user: current_user, uploaded_file: params.dig(:profile_photo, :photo), request_id: request.request_id
          )
          render_photo
        end

        def destroy
          authorize current_user, :destroy_photo?
          ::Users::ProfilePhotos::RemoveService.call(user: current_user, request_id: request.request_id)
          render_photo
        end

        private

        def render_photo
          response.set_header('Cache-Control', 'private, no-store')
          render_success(data: { photo_url: ::Users::ProfilePhotos::UrlBuilder.call(user: current_user.reload) })
        end
      end
    end
  end
end
