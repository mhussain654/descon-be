# frozen_string_literal: true

require 'rails_helper'

# The whole fee-stage chain, run for real apart from KuickPay's HTTP (stubbed): a candidate passes the
# medical, the fee stage opens on its own, the voucher is issued, KuickPay is asked to text the code, our own
# fee SMS goes out, the app shows the code, and a KuickPay settlement for that amount marks the fee paid.
# Run with a 51 rupee fee: KuickPay refuses a voucher below 51.
RSpec.describe Payments::IssueFeeVoucherJob do
  include ActiveJob::TestHelper

  before do
    only_spec_document_requirements!
    ensure_staff_authorization_reference_data!
    ensure_canonical_workflow_stages!
    OnboardingFeeSetting.current.update!(amount: 51)
    create(:sms_template, message_code: 'fee_pending', template_id_en: '20009')
  end

  let(:staff) { create(:user, role: 'business_unit_admin') }

  def stage(code) = WorkflowStage.find_by!(code:)

  def ksa_candidate_at_nomination
    candidate = create(:candidate, status_code: 'verified', mobile_number: '+923001234567')
    assignment = create(:candidate_assignment, candidate:, country: process_country(:saudi_arabia),
                                               current_workflow_stage: stage('verified'))
    approve_documents(assignment)
    [candidate, assignment]
  end

  def approve_documents(assignment)
    passport = DocumentType.find_or_create_by!(code: 'passport') do |record|
      record.assign_attributes(name_en: 'Passport', name_ur: 'پاسپورٹ', active: true)
    end
    create(:document_requirement, document_type: passport, country: assignment.country, project: assignment.project,
                                  craft: assignment.craft, required: true)
    create(:candidate_document, candidate_assignment: assignment, document_type: passport, status_code: 'verified',
                                verified_by: staff, verified_at: Time.current)
    create_verified_bank_detail(assignment:)
  end

  def kuickpay_body(requests, path) = JSON.parse(requests.find { |request| request.path.end_with?(path) }.body)

  it 'issues a 51 rupee voucher, has KuickPay and us text the candidate, shows the code and settles it' do
    candidate, assignment = ksa_candidate_at_nomination
    requests = []

    with_kuickpay_voucher_configured do
      stub_kuickpay_hybrid(requests:)
      CandidateWorkflows::MedicalSkipService.call(actor: staff, candidate:, reason: 'Client waived it',
                                                  request_id: 'req-fee-flow')
      expect(assignment.reload.current_workflow_stage.code).to eq('fee_pending')

      perform_enqueued_jobs(only: described_class)

      payment = Payment.sole
      expect(payment).to have_attributes(amount: 51, status_code: 'checkout_pending',
                                         voucher_number: expected_kuickpay_id(payment))
      expect(kuickpay_body(requests, '/insertPPMVoucher')).to include('amount1' => 51, 'totalAmount' => 51,
                                                                      'amountAfterDueDate' => 51)
      expect(kuickpay_body(requests, '/api/sendSMS')).to include('amount' => '51',
                                                                 'consumerNo' => expected_kuickpay_id(payment),
                                                                 'cellNumberSMS' => '03001234567')

      fee_sms = CandidateSmsDelivery.find_by!(message_code: 'fee_pending')
      with_env('SMS_PROVIDER' => 'test') { perform_enqueued_jobs(only: CandidateSms::DeliveryJob) }
      expect(fee_sms.reload.status).to eq('sent')

      eligibility = Payments::EligibilityService.call(candidate: candidate.reload)
      expect(eligibility.open_voucher).to eq(payment)

      row = kuickpay_settlement(consumer_number: payment.voucher_number, amount: 51)
      stub_kuickpay_hybrid(settlements: [row], requests:)
      expect(Payments::SettleVouchersService.call).to eq(1)
    end

    expect(Payment.sole).to be_paid
    expect(assignment.candidate_stage_histories.pluck(:stage_code)).to include('fee_pending', 'fee_paid')
  end
end
