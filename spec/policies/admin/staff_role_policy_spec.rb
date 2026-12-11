# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::StaffRolePolicy do
  before { ensure_staff_authorization_reference_data! }

  it 'gives the tiers at or below a Super User, without the developer tier' do
    super_user = create(:user, role: 'super_user')

    expect(described_class.new(super_user, Role).index?).to be(true)
    expect(described_class::Scope.new(super_user, Role).resolve.pluck(:code))
      .to contain_exactly('super_user', 'business_unit_admin', 'executive')
  end

  it 'gives nobody without staff users access any tier' do
    executive = create(:user, role: 'executive')

    expect(described_class.new(executive, Role).index?).to be(false)
    expect(described_class::Scope.new(executive, Role).resolve).to be_empty
  end
end
