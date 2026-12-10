# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Adds a staff tier or changes one (names, rank, scope kind, in use) from
      # the developer's access control page. Answers with the whole page's data.
      class StaffTiersController < ProtectedStaffController
        FIELDS = %i[name_en name_ur rank scope_kind active].freeze

        def create
          authorize :access_control, :update?, policy_class: ::Admin::AccessControlPolicy
          ::Access::TierService.call(actor: current_user, request_id: request.request_id,
                                     attributes: tier_params(:code, *FIELDS))
          render_success(data: snapshot, status: :created)
        end

        def update
          authorize :access_control, :update?, policy_class: ::Admin::AccessControlPolicy
          ::Access::TierService.call(actor: current_user, request_id: request.request_id,
                                     role: ::Role.find_by!(code: params.expect(:code)),
                                     attributes: tier_params(*FIELDS))
          render_success(data: snapshot)
        end

        private

        def tier_params(*fields) = params.expect(tier: fields).to_h

        def snapshot = ::Admin::AccessControl::SnapshotSerializer.new.as_json
      end
    end
  end
end
