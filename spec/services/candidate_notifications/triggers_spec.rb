# frozen_string_literal: true

require 'rails_helper'

# The notifications raised by something other than a workflow stage change.
RSpec.describe 'Candidate notifications raised by staff decisions and payments' do # rubocop:disable RSpec/DescribeClass
  before do
    ensure_staff_authorization_reference_data!
    ensure_canonical_workflow_stages!
    switch_on_notifications!
  end

  let(:candidate) { create(:candidate) }

  def assignment_at(stage_code)
    create(:candidate_assignment, candidate:, current_workflow_stage: WorkflowStage.find_by!(code: stage_code))
  end

  def codes = CandidateNotification.order(:id).pluck(:message_code)

  def review_photo(decision)
    candidate.profile_photo.attach(fixture_upload('test.jpg', 'image/jpeg'))
    Admin::CandidateProfilePhotos::DecisionService.call(
      actor: create(:user), candidate:, decision:, request_id: 'req-photo'
    )
  end

  it 'says the bank details were approved, naming them in both languages' do
    assignment = assignment_at('registered')
    create(:candidate_bank_detail, candidate_assignment: assignment)

    Admin::CandidateBankDetails::DecisionService.call(
      actor: create(:user, role: 'executive'), candidate:, decision: 'verified', rejection_reason: nil,
      request_id: 'req-bank'
    )

    approved = CandidateNotification.find_by!(message_code: 'document_approved')
    expect(approved.variables['document'].values).to all(be_present)
  end

  it 'says how a profile photo review went' do
    assignment_at('registered')

    review_photo('approved')
    review_photo('rejected')

    expect(codes).to eq(%w[profile_photo_approved profile_photo_rejected])
  end

  it 'stays quiet about the photo of a candidate who is on no assignment' do
    review_photo('approved')

    expect(codes).to be_empty
  end

  it 'says a payment failed, but not that the candidate cancelled one' do
    assignment = assignment_at('fee_pending')

    %w[FAILED CANCELLED].each do |status|
      payment = create(:payment, candidate_assignment: assignment, status_code: 'checkout_pending')
      notification = Payments::Providers::Notification.new(
        provider_code: 'kuickpay', event_source: 'callback', event_key: status, provider_order_id: status,
        amount: payment.amount, currency_code: payment.currency_code, payload: {}, provider_transaction_id: status,
        provider_status_code: status, provider_response_code: '05', occurred_at: Time.current
      )
      Payments::PaymentStateApplier.call(payment:, assignment:, candidate:, notification:, request_id: status)
    end

    expect(codes).to eq(['payment_failed'])
  end

  it 'says a voucher expired only while the fee is still owed' do
    owed = assignment_at('fee_pending')
    settled = create(:candidate_assignment, current_workflow_stage: WorkflowStage.find_by!(code: 'fee_paid'))
    [owed, settled].each do |assignment|
      create(:payment, candidate_assignment: assignment, provider_code: 'kuickpay_voucher',
                       status_code: 'checkout_pending', provider_order_id: SecureRandom.hex(6),
                       checkout_expires_at: 3.days.ago)
    end

    Payments::ExpireVouchersService.call

    expect(CandidateNotification.pluck(:message_code, :candidate_assignment_id))
      .to eq([['voucher_expired', owed.id]])
  end
end
