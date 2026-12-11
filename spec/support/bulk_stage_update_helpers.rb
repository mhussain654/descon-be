# frozen_string_literal: true

# Candidates on the Qatar process at a stage, and staff who may use the Bulk
# stage update page, for the bulk stage update specs.
module BulkStageUpdateHelpers
  def qatar_candidate_at(stage_code, candidate: {}, **assignment_attributes)
    candidate = create(:candidate, status_code: stage_code, **candidate)
    assignment = create(:candidate_assignment, candidate:, country: process_country(:qatar),
                                               current_workflow_stage: WorkflowStage.find_by!(code: stage_code),
                                               **assignment_attributes)
    [candidate, assignment]
  end

  # A staff member on a tier, given the bulk stage update module at `level` for themselves.
  def staff_with_bulk_stage_updates(level, role: Role::BUSINESS_UNIT_ADMIN)
    user = create(:user, role:)
    UserModuleLevel.create!(user:, access_module: AccessModule.find_by!(code: 'bulk_stage_updates'), level:,
                            granted_by: create(:user, role: Role::DEVELOPER))
    user.reload
  end
end

RSpec.configure { |config| config.include BulkStageUpdateHelpers }
