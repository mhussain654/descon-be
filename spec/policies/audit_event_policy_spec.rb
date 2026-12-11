# frozen_string_literal: true

require 'rails_helper'

RSpec.describe AuditEventPolicy do
  before do
    ensure_staff_authorization_reference_data!
  end

  describe '#index?' do
    it 'allows only staff with read on the audit log module (developers and Business Unit Admins, by default)' do
      allowed_actors = %w[developer mps management].map { |role| create_staff_persona(role) }
      denied_actors = %w[admin hr finance].map { |role| create_staff_persona(role) }

      expect(allowed_actors).to all(satisfy { |actor| described_class.new(actor, AuditEvent).index? })
      expect(denied_actors).to all(satisfy { |actor| described_class.new(actor, AuditEvent).index? == false })
      expect(described_class.new(nil, AuditEvent).index?).to be(false)
    end

    it 'denies an inactive user' do
      inactive_developer = create(:user, role: 'developer', active: false)

      expect(described_class.new(inactive_developer, AuditEvent).index?).to be(false)
    end

    it 'denies a user when the audit log module is switched off' do
      developer = create(:user, role: 'developer')
      deactivate_module_for!('view_audit_events')

      expect(described_class.new(developer, AuditEvent).index?).to be(false)
    end
  end

  describe '::Scope' do
    it 'resolves the full scope for a permitted actor and none for a denied one' do
      developer = create(:user, role: 'developer')
      hr = create(:user, role: 'executive')
      create(:audit_event)

      expect(described_class::Scope.new(developer, AuditEvent.all).resolve.count).to eq(1)
      expect(described_class::Scope.new(hr, AuditEvent.all).resolve.count).to eq(0)
    end
  end
end
