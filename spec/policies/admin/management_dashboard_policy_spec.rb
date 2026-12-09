# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::ManagementDashboardPolicy do
  before do
    ensure_staff_authorization_reference_data!
  end

  describe '#show?' do
    it 'allows staff with read on the dashboard module and denies those without it' do
      admin = create(:user, role: 'super_user')
      management = create(:user, :management)
      denied_actors = %w[hr mps finance].map { |role| create_staff_without('view_management_dashboard', role) }

      expect(described_class.new(admin, :management_dashboard).show?).to be(true)
      expect(described_class.new(management, :management_dashboard).show?).to be(true)
      expect(denied_actors).to all(satisfy { |actor| described_class.new(actor, :management_dashboard).show? == false })
      expect(described_class.new(nil, :management_dashboard).show?).to be(false)
    end

    it 'denies an inactive user' do
      inactive_management = create(:user, :management, active: false)

      expect(described_class.new(inactive_management, :management_dashboard).show?).to be(false)
    end

    it 'denies a user when the module behind view_management_dashboard is switched off' do
      management = create(:user, :management)
      deactivate_module_for!('view_management_dashboard')

      expect(described_class.new(management, :management_dashboard).show?).to be(false)
    end
  end
end
