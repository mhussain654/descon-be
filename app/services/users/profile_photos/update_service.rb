# frozen_string_literal: true

module Users
  module ProfilePhotos
    # Validates real image content and atomically replaces the signed-in staff member's photo.
    class UpdateService < ApplicationService
      ALLOWED_CONTENT_TYPES = %w[image/jpeg image/png image/webp].freeze
      MAX_FILE_BYTES = ENV.fetch('STAFF_PROFILE_PHOTO_MAX_BYTES', 5.megabytes).to_i
      FIELD = 'profile_photo.photo'

      def initialize(user:, uploaded_file:, request_id:)
        @user = user
        @uploaded_file = uploaded_file
        @request_id = request_id
      end

      def call
        validate_upload!
        content_type = detected_content_type

        User.transaction do
          @user.profile_photo.attach(io: rewound_tempfile, filename: filename_for(content_type), content_type:)
          create_audit_event!
        end
        @user
      end

      private

      def validate_upload!
        raise MissingFileError.new(field: FIELD) if @uploaded_file.blank? || !@uploaded_file.respond_to?(:tempfile)
        raise EmptyFileError.new(field: FIELD) if @uploaded_file.size.to_i.zero?
        raise FileTooLargeError.new(field: FIELD) if @uploaded_file.size.to_i > MAX_FILE_BYTES
      end

      def detected_content_type
        content_type = ::Candidates::Documents::UploadedFileInspector.call(uploaded_file: @uploaded_file).content_type
        return content_type if ALLOWED_CONTENT_TYPES.include?(content_type)

        raise UnsupportedFileTypeError.new(field: FIELD, message: I18n.t('api.errors.unsupported_photo_type'))
      end

      def rewound_tempfile = @uploaded_file.tempfile.tap(&:rewind)
      def filename_for(content_type) = "profile-photo.#{content_type.split('/').last.sub('jpeg', 'jpg')}"

      def create_audit_event!
        AuditEvent.create!(
          actor: @user, entity_type: 'User', entity_id: @user.id, action_code: 'staff_profile_photo_updated',
          request_id: @request_id, metadata: { user_public_id: @user.public_id }, occurred_at: Time.current
        )
      end
    end
  end
end
