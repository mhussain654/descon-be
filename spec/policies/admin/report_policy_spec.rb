# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::ReportPolicy do
  before do
    ensure_staff_authorization_reference_data!
  end

  describe '#index?' do
    it 'allows staff with read on reports (every tier by default) and denies those without it' do
      admin = create(:user, role: 'super_user')
      mps = create(:user, role: 'business_unit_admin')
      management = create(:user, :management)
      denied_actors = [create_staff_without('view_reports'), create_staff_without('view_reports', 'finance')]

      expect(described_class.new(admin, :report).index?).to be(true)
      expect(described_class.new(mps, :report).index?).to be(true)
      expect(described_class.new(management, :report).index?).to be(true)
      expect(denied_actors).to all(satisfy { |actor| described_class.new(actor, :report).index? == false })
      expect(described_class.new(nil, :report).index?).to be(false)
    end

    it 'denies an inactive user' do
      inactive_mps = create(:user, role: 'business_unit_admin', active: false)

      expect(described_class.new(inactive_mps, :report).index?).to be(false)
    end

    it 'denies a user when the module behind view_reports is switched off' do
      management = create(:user, :management)
      deactivate_module_for!('view_reports')

      expect(described_class.new(management, :report).index?).to be(false)
    end
  end

  describe '#show?' do
    it 'delegates to #index?' do
      mps = create(:user, role: 'business_unit_admin')
      hr = create_staff_without('view_reports')

      expect(described_class.new(mps, :report).show?).to be(true)
      expect(described_class.new(hr, :report).show?).to be(false)
    end
  end

  describe '#export?' do
    it 'delegates to #index?' do
      mps = create(:user, role: 'business_unit_admin')
      hr = create_staff_without('view_reports')

      expect(described_class.new(mps, :report).export?).to be(true)
      expect(described_class.new(hr, :report).export?).to be(false)
    end
  end

  describe '::Scope' do
    it 'resolves the full report-type list for a permitted actor and none for a denied one' do
      management = create(:user, :management)
      hr = create_staff_without('view_reports')
      report_types = %w[status_summary trend]

      expect(described_class::Scope.new(management, report_types).resolve).to eq(report_types)
      expect(described_class::Scope.new(hr, report_types).resolve).to eq([])
    end
  end
end
