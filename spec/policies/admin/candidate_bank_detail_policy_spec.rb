# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::CandidateBankDetailPolicy do
  before do
    ensure_staff_authorization_reference_data!
  end

  it 'grants masked access to view_payments roles and unmasked/proof access to manage_payments roles' do
    bank_detail = create(:candidate_bank_detail)

    admin_policy = described_class.new(create(:user, role: 'super_user'), bank_detail)
    finance_policy = described_class.new(create(:user, :finance), bank_detail)
    management_policy = described_class.new(create(:user, :management), bank_detail)
    hr_policy = described_class.new(create(:user, role: 'executive'), bank_detail)

    expect(admin_policy.show?).to be(true)
    expect(admin_policy.access_proof?).to be(true)
    expect(admin_policy.view_unmasked?).to be(true)

    expect(finance_policy.show?).to be(true)
    expect(finance_policy.access_proof?).to be(true)
    expect(finance_policy.view_unmasked?).to be(true)

    expect(management_policy.show?).to be(true)
    expect(management_policy.access_proof?).to be(false)
    expect(management_policy.view_unmasked?).to be(false)

    expect(hr_policy.show?).to be(false)
    expect(hr_policy.access_proof?).to be(false)
  end

  it 'lets only staff who can see full bank details verify or reject them' do
    bank_detail = create(:candidate_bank_detail)

    [create(:user, :finance), create(:user, role: 'super_user')].each do |user|
      expect(described_class.new(user, bank_detail)).to have_attributes(verify?: true, reject?: true, check?: false)
    end
    %w[business_unit_admin executive].each do |role|
      expect(described_class.new(create(:user, role:), bank_detail))
        .to have_attributes(verify?: false, reject?: false, check?: false)
    end
  end

  it 'lets an Executive see, mark ready and reject them under two-step approval, and an approver verify them' do
    enable_document_approval!
    bank_detail = create(:candidate_bank_detail)

    expect(described_class.new(create(:user, role: 'executive'), bank_detail))
      .to have_attributes(show?: true, access_proof?: true, view_unmasked?: true, check?: true, reject?: true,
                          verify?: false)
    expect(described_class.new(create(:user, role: 'business_unit_admin'), bank_detail))
      .to have_attributes(check?: true, reject?: true, verify?: true)
    expect(described_class.new(create(:user, :management), bank_detail))
      .to have_attributes(view_unmasked?: false, check?: false, reject?: false, verify?: false)
  end

  it 'scopes only current bank-detail versions for authorized staff' do
    current_record = create(:candidate_bank_detail)
    create(:candidate_bank_detail, superseded_at: Time.current)
    actor = create(:user, :finance)

    scoped_records = described_class::Scope.new(actor, CandidateBankDetail.all).resolve

    expect(scoped_records).to include(current_record)
    expect(scoped_records.where.not(superseded_at: nil)).to be_empty
  end
end
