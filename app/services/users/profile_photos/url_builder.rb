# frozen_string_literal: true

module Users
  module ProfilePhotos
    # Builds a short-lived signed proxy path without exposing a storage key or permanent public URL.
    class UrlBuilder < ApplicationService
      TTL = ENV.fetch('STAFF_PROFILE_PHOTO_URL_TTL_SECONDS', 1.hour.to_i).to_i.seconds

      def initialize(user:)
        @user = user
      end

      def call
        return unless @user.profile_photo.attached?

        blob = @user.profile_photo.blob
        Rails.application.routes.url_helpers.rails_service_blob_proxy_path(
          blob.signed_id(expires_in: TTL), blob.filename, disposition: 'inline', only_path: true
        )
      end
    end
  end
end
