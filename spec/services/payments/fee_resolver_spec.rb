# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Payments::FeeResolver do
  before { ensure_canonical_workflow_stages! }

  let(:assignment) { create(:candidate_assignment) }

  it 'uses the default unless the assignment has an override' do
    OnboardingFeeSetting.current.update!(amount: '26800')
    expect(described_class.amount(assignment)).to eq(BigDecimal('26800'))
    assignment.update!(onboarding_fee_amount: '25000')
    expect(described_class.amount(assignment)).to eq(BigDecimal('25000'))
  end

  it 'keeps an active bill amount after the default changes' do
    create(:payment, candidate_assignment: assignment, amount: '24000', status_code: 'checkout_pending',
                     checkout_expires_at: 10.minutes.from_now)
    OnboardingFeeSetting.current.update!(amount: '26800')

    expect(described_class.amount(assignment)).to eq(BigDecimal('24000'))
  end

  it 'keeps a settled payment amount' do
    create(:payment, candidate_assignment: assignment, amount: '23000')
    OnboardingFeeSetting.current.update!(amount: '26800')

    expect(described_class.amount(assignment)).to eq(BigDecimal('23000'))
  end

  it 'ignores expired and failed attempts' do
    create(:payment, candidate_assignment: assignment, status_code: 'failed')
    create(:payment, candidate_assignment: assignment, status_code: 'checkout_pending',
                     checkout_expires_at: 1.minute.ago)
    OnboardingFeeSetting.current.update!(amount: '26800')

    expect(described_class.amount(assignment)).to eq(BigDecimal('26800'))
  end

  it "leaves KuickPay's voucher charge out of the fee, and adds it to what the candidate pays by voucher" do
    OnboardingFeeSetting.current.update!(amount: '30000', kuickpay_voucher_fee: '60')
    expect(described_class.voucher_amount(assignment)).to eq(BigDecimal('30060'))

    create(:payment, candidate_assignment: assignment, amount: '90060', kuickpay_fee_amount: '60',
                     status_code: 'checkout_pending', checkout_expires_at: 10.minutes.from_now)
    OnboardingFeeSetting.current.update!(kuickpay_voucher_fee: '75')

    expect(described_class.amount(assignment)).to eq(BigDecimal('90000'))
    expect(described_class.voucher_amount(assignment)).to eq(BigDecimal('90060'))
  end

  it 'does not carry an override to a later assignment' do
    assignment.update!(onboarding_fee_amount: '23000')
    later = create(:candidate_assignment, candidate: assignment.candidate)
    OnboardingFeeSetting.current.update!(amount: '26800')

    expect(described_class.amount(later)).to eq(BigDecimal('26800'))
  end

  describe '.amounts_by_assignment' do
    it 'gives each assignment its fee and voucher amount, marking a fee of its own' do
      OnboardingFeeSetting.current.update!(amount: '26800', kuickpay_voucher_fee: '60')
      own = create(:candidate_assignment, onboarding_fee_amount: '20000')
      billed = create(:candidate_assignment)
      create(:payment, candidate_assignment: billed, amount: '24060', kuickpay_fee_amount: '60',
                       status_code: 'checkout_pending', checkout_expires_at: 10.minutes.from_now)

      amounts = described_class.amounts_by_assignment([assignment, own, billed])

      expect(amounts.fetch(assignment.id)).to eq(fee_amount: BigDecimal('26800'), voucher_amount: BigDecimal('26860'),
                                                 own_fee: false)
      expect(amounts.fetch(own.id)).to eq(fee_amount: BigDecimal('20000'), voucher_amount: BigDecimal('20060'),
                                          own_fee: true)
      expect(amounts.fetch(billed.id)).to eq(fee_amount: BigDecimal('24000'), voucher_amount: BigDecimal('24060'),
                                             own_fee: true)
    end
  end
end
