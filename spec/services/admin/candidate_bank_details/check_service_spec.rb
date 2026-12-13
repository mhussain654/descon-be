# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::CandidateBankDetails::CheckService do
  before do
    ensure_staff_authorization_reference_data!
    enable_document_approval!
  end

  let(:executive) { create(:user, role: Role::EXECUTIVE) }

  def check(candidate) = described_class.call(actor: executive, candidate:, request_id: 'req-1')

  it 'marks them ready, leaves them submitted, records who did and tells the candidate nothing' do
    candidate = candidate_with_documents(checked: false)

    bank_detail = check(candidate)

    expect(AuditEvent.where(action_code: 'candidate_bank_detail_checked', actor: executive).count).to eq(1)
    expect([CandidateNotification.count, CandidateSmsDelivery.count]).to eq([0, 0])
    expect(bank_detail.reload).to have_attributes(status_code: 'submitted', checked_by: executive)
    expect(bank_detail).to be_awaiting_approval
    expect(candidate.reload.current_assignment.current_workflow_stage.code).to eq('under_verification')
  end

  it 'refuses bank details already marked, already reviewed or never added' do
    candidate = candidate_with_documents(checked: false)
    check(candidate)

    expect { check(candidate) }.to raise_error(DocumentAlreadyCheckedError)
    expect { check(candidate_with_documents(bank: 'verified')) }.to raise_error(DocumentAlreadyReviewedError)
    expect { check(candidate_with_documents(bank: nil)) }.to raise_error(CandidateBankDetailNotFoundError)
    expect { check(create(:candidate)) }.to raise_error(CandidateBankDetailNotFoundError)
  end
end
