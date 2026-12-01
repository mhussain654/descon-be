# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Skips a candidate's medical when the client waives it: both medical
      # stages are passed, the result is recorded as "not required" with the
      # staff member's reason, and the candidate moves on to the fee stage.
      class CandidateMedicalSkipsController < ProtectedStaffController
        include IdempotentRequestHandling

        def create
          authorize candidate, :create_transition?, policy_class: ::Admin::CandidateWorkflowPolicy

          render_idempotent_response(
            scope: 'admin.candidate_medical_skips.create', subject: current_user,
            fingerprint: { candidate_id: candidate.public_id, reason: }.to_json, required: true
          ) { skip_medical }
        end

        private

        def candidate
          @candidate ||= policy_scope(::Candidate, policy_scope_class: ::Admin::CandidateWorkflowPolicy::Scope)
                         .find_by!(public_id: params.expect(:candidate_id))
        end

        def skip_medical
          snapshot = ::CandidateWorkflows::MedicalSkipService.call(actor: current_user, candidate:, reason:,
                                                                   request_id: request.request_id)
          set_private_state_headers(updated_at: candidate.current_assignment&.reload&.updated_at,
                                    etag_key: "#{candidate.public_id}:medical_skip")
          success_payload(data: { workflow: ::CandidateWorkflows::StateSerializer.new(snapshot).as_json },
                          status: :created)
        end

        def reason = params.expect(medical_skip: [:reason])[:reason].to_s
      end
    end
  end
end
