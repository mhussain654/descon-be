# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::ReferenceDataPolicy do
  before do
    ensure_staff_authorization_reference_data!
  end

  it 'allows index for view-candidates and manage-candidates roles alike' do
    mps = create(:user, role: 'business_unit_admin')
    hr = create(:user, role: 'executive')

    expect(described_class.new(mps, :reference_data).index?).to be(true)
    expect(described_class.new(hr, :reference_data).index?).to be(true)
  end

  it 'denies index for a role with neither permission' do
    actor = create_staff_without('view_candidates')

    expect(described_class.new(actor, :reference_data).index?).to be(false)
  end

  it 'allows managing reference data only with the reference data module (the developer and Super Users)' do
    rules = %i[create? update? retire? manage? restore? destroy?]
    %w[developer admin].each do |role|
      policy = described_class.new(create_staff_persona(role), :reference_data)
      rules.each { |rule| expect(policy.public_send(rule)).to be(true) }
    end
    %w[mps hr].each do |role|
      expect(described_class.new(create_staff_persona(role), :reference_data)).not_to be_create
      expect(described_class.new(create_staff_persona(role), :reference_data)).not_to be_manage
    end
  end

  describe 'ManagedScope' do
    it 'resolves to every row, retired ones too, for a developer' do
      create(:country, code: 'ref_policy_managed_off', active: false)

      resolved = described_class::ManagedScope.new(create(:user, role: 'developer'), Country.unscope(where: :active))

      expect(resolved.resolve.pluck(:code)).to include('ref_policy_managed_off')
    end

    it 'resolves to none for staff without the reference data module' do
      expect(described_class::ManagedScope.new(create(:user, role: 'business_unit_admin'), WorkflowStage).resolve.count)
        .to eq(0)
    end
  end

  describe 'Scope' do
    it 'resolves to only active records for an authorized viewer' do
      create(:country, code: 'ref_policy_active', active: true)
      create(:country, code: 'ref_policy_inactive', active: false)
      mps = create(:user, role: 'business_unit_admin')

      resolved = described_class::Scope.new(mps, Country).resolve

      expect(resolved.pluck(:code)).to include('ref_policy_active')
      expect(resolved.pluck(:code)).not_to include('ref_policy_inactive')
    end

    it 'resolves to none for an unauthorized viewer' do
      create(:country, code: 'ref_policy_scope_none', active: true)
      actor = create_staff_without('view_candidates')

      expect(described_class::Scope.new(actor, Country).resolve.count).to eq(0)
    end
  end
end
