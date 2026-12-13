# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Marks a candidate's current bank details ready for approval, the first
      # step of two-step approval (Admin::CandidateBankDetails::CheckService).
      class CandidateBankDetailChecksController < ProtectedStaffController
        include CandidateBankDetailReview

        def create
          authorize CandidateBankDetail, :check?, policy_class: ::Admin::CandidateBankDetailPolicy

          render_idempotent_review(scope: 'admin.candidate_bank_details.checks.create') do
            ::Admin::CandidateBankDetails::CheckService.call(
              actor: current_user, candidate: review_candidate, request_id: request.request_id
            )
          end
        end
      end
    end
  end
end
