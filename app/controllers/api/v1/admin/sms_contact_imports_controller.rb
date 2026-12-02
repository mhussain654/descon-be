# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Contact SMS uploads (developers only): upload an Excel/CSV file of people
      # who are not candidates into a group -- an existing one, or a new one
      # named in the request (`create`, SmsContacts::ImportService) -- list recent
      # uploads (`index`) and page through one upload's row report (`rows`).
      class SmsContactImportsController < ProtectedStaffController
        include AdminContactSmsHandling

        RECENT_LIMIT = 50

        def index
          authorize_contact_sms
          imports = contact_sms_scope(::SmsContactImport).includes(:created_by, :sms_contact_group)
                                                         .order(created_at: :desc).limit(RECENT_LIMIT)
          render_success(data: imports.map { |import| ::Admin::SmsContacts::ImportSerializer.new(import).as_json })
        end

        def create
          authorize_contact_sms
          imported = ::SmsContacts::ImportService.call(
            actor: current_user, file: uploaded_file, group_id: import_params[:group_id],
            group_name: import_params[:group_name], request_id: request.request_id
          )
          render_success(data: ::Admin::SmsContacts::ImportSerializer.new(imported).as_json, status: :created)
        end

        def rows
          authorize_contact_sms
          import = contact_sms_scope(::SmsContactImport).find_by!(public_id: params.expect(:id))
          records, pagination = paginated(filtered_rows(import))
          render_collection(data: records.map { |row| ::Admin::SmsContacts::ImportRowSerializer.new(row).as_json },
                            pagination:)
        end

        private

        def import_params
          @import_params ||= params.fetch(:sms_contact_import, {}).permit(:file, :group_id, :group_name)
        end

        def uploaded_file
          file = import_params[:file]
          file.respond_to?(:original_filename) ? file : nil
        end

        def filtered_rows(import)
          status = params.dig(:filter, :status).to_s
          scope = import.rows.order(:row_number)
          return scope if status.blank?
          unless ::SmsContactImportRow::STATUSES.include?(status)
            raise InvalidQueryParameterError.new(field: 'filter.status')
          end

          scope.where(status:)
        end
      end
    end
  end
end
