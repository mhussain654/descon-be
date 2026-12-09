# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::MpsDashboardPolicy do
  before do
    ensure_staff_authorization_reference_data!
  end

  describe '#show?' do
    it 'allows staff with read on the dashboard module and denies those without it' do
      admin = create(:user, role: 'super_user')
      mps = create(:user, role: 'business_unit_admin')
      denied_actors = %w[hr finance management].map { |role| create_staff_without('view_mps_dashboard', role) }

      expect(described_class.new(admin, :mps_dashboard).show?).to be(true)
      expect(described_class.new(mps, :mps_dashboard).show?).to be(true)
      expect(denied_actors).to all(satisfy { |actor| described_class.new(actor, :mps_dashboard).show? == false })
      expect(described_class.new(nil, :mps_dashboard).show?).to be(false)
    end

    it 'denies an inactive user' do
      inactive_mps = create(:user, role: 'business_unit_admin', active: false)

      expect(described_class.new(inactive_mps, :mps_dashboard).show?).to be(false)
    end

    it 'denies a user when the module behind view_mps_dashboard is switched off' do
      mps = create(:user, role: 'business_unit_admin')
      deactivate_module_for!('view_mps_dashboard')

      expect(described_class.new(mps, :mps_dashboard).show?).to be(false)
    end
  end
end
