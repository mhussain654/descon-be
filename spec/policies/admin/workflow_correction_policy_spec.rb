# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::WorkflowCorrectionPolicy do
  before { ensure_staff_authorization_reference_data! }

  let(:candidate) { create(:candidate) }

  describe '#show? and #update?' do
    it 'allows the developer and Super Users, who hold the workflow corrections module' do
      %w[developer admin].each do |role|
        actor = create_staff_persona(role)
        expect(described_class.new(actor, candidate).show?).to be(true)
        expect(described_class.new(actor, candidate).update?).to be(true)
      end
    end

    it 'denies every tier without the workflow corrections module' do
      %w[hr mps finance management].each do |role|
        actor = create_staff_persona(role)
        expect(described_class.new(actor, candidate).show?).to be(false)
        expect(described_class.new(actor, candidate).update?).to be(false)
      end
    end

    it 'denies an unauthenticated actor' do
      expect(described_class.new(nil, candidate).update?).to be(false)
    end
  end
end
