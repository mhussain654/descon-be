# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::CandidateSmsMessagePolicy do
  before { ensure_staff_authorization_reference_data! }

  describe '#index? and #create?' do
    it 'allows the staff who hold calls and SMS: the developer, and anyone given it' do
      [create_staff_persona('developer'),
       create_staff_persona('admin', module_levels_by_code: { calls_and_sms: 'write' })].each do |actor|
        policy = described_class.new(actor, CandidateSmsDelivery)
        role = actor.role

        expect([policy.index?, policy.create?]).to eq([true, true]), role
      end
    end

    it 'denies staff without calls and SMS (every tier but developer, by default)' do
      %w[admin mps hr finance management].each do |role|
        policy = described_class.new(create_staff_persona(role), CandidateSmsDelivery)

        expect([policy.index?, policy.create?]).to eq([false, false]), role
      end
    end

    it 'denies an unauthenticated actor' do
      expect(described_class.new(nil, CandidateSmsDelivery).create?).to be(false)
    end
  end
end
