# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::TeamAccessPolicy do
  let(:super_user) { create(:user, role: 'super_user') }
  let(:executive) { create(:user, role: 'executive') }

  before { ensure_staff_authorization_reference_data! }

  it 'lets a Super User see and change the people below them' do
    policy = described_class.new(super_user, executive)

    expect([policy.index?, policy.show?, policy.update?]).to all(be(true))
  end

  it 'lets a Business Unit Admin see and change an Executive (team assignments write)' do
    expect(described_class.new(create(:user, role: 'business_unit_admin'), executive).update?).to be(true)
  end

  it 'gives an Executive no Team access page' do
    expect(described_class.new(executive, create(:user, role: 'executive')).index?).to be(false)
    expect(described_class::Scope.new(executive, User.all).resolve).to be_empty
  end

  it 'lets someone with team assignments read look but not change' do
    viewer = create(:user, role: 'business_unit_admin',
                           module_levels_by_code: { 'team_assignments' => 'read' })
    policy = described_class.new(viewer, executive)

    expect([policy.show?, policy.update?]).to eq([true, false])
  end

  it 'refuses a person outside the team' do
    expect(described_class.new(executive, super_user).show?).to be(false)
    expect(described_class.new(super_user, create(:user, role: 'super_user')).show?).to be(false)
  end
end
