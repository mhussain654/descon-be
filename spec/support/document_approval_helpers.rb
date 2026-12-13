# frozen_string_literal: true

# Candidates with submitted documents at the Under Verification stage, for the
# two-step document approval specs.
module DocumentApprovalHelpers
  def enable_document_approval! = AppFeatureSetting.current.update!(document_approval_enabled: true)

  # `checked`: whether every required document, and submitted bank details, were
  # marked ready. `bank`: the bank details' status, nil for none.
  def candidate_with_documents(country: :qatar, checked: true, bank: 'submitted', **attributes)
    candidate = create(:candidate, status_code: 'under_verification', **attributes)
    stage = WorkflowStage.find_by!(code: 'under_verification')
    assignment = create(:candidate_assignment, candidate:, country: process_country(country),
                                               current_workflow_stage: stage)
    submission = create(:candidate_document_submission, candidate_assignment: assignment)
    2.times { add_submitted_document(assignment, submission, checked:) }
    add_bank_detail(assignment, bank, checked:) if bank
    candidate
  end

  def add_submitted_document(assignment, submission, checked: true, required: true, code: nil)
    document_type = (code && DocumentType.find_by(code:)) || create(:document_type, **{ code: }.compact)
    if required
      create(:document_requirement, document_type:, country: assignment.country, project: assignment.project,
                                    craft: assignment.craft, required: true)
    end
    document = create(:candidate_document, candidate_assignment: assignment, document_type:,
                                           status_code: 'under_verification', **checked_attributes(checked))
    create(:candidate_document_submission_item, candidate_document_submission: submission, candidate_document: document,
                                                requirement_code: document_type.code, required:)
    document
  end

  def checked_attributes(checked)
    checked ? { checked_at: Time.current, checked_by: document_checker } : {}
  end

  def document_checker = @document_checker ||= create(:user, role: Role::EXECUTIVE, name: 'Umair Shouqat')

  def add_bank_detail(assignment, status, checked: true)
    reviewed = status == 'submitted' ? checked_attributes(checked) : { reviewed_at: Time.current }
    reviewed[:rejection_reason] = 'The name does not match.' if status == 'rejected'
    create(:candidate_bank_detail, candidate_assignment: assignment, status_code: status, **reviewed)
  end

  def current_documents(candidate) = candidate.current_assignment.candidate_documents.current_version
end

RSpec.configure { |config| config.include DocumentApprovalHelpers }
