# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::WorkflowStageCallScriptPolicy do
  before do
    ensure_staff_authorization_reference_data!
    # db:seed creates real WorkflowStageCallScript rows against a freshly
    # prepared test database (see spec/tasks/db_seed_spec.rb's comment on
    # db:prepare running seeds outside any rolled-back RSpec transaction);
    # the Scope example below asserts an exact row count, so it needs a
    # clean slate regardless of what seeded earlier.
    WorkflowStageCallScript.delete_all
  end

  describe '#index? and #update?' do
    it 'allows the developer, who holds developer tools' do
      actor = create_staff_persona('developer')
      expect(described_class.new(actor, WorkflowStageCallScript).index?).to be(true)
      expect(described_class.new(actor, WorkflowStageCallScript).update?).to be(true)
    end

    it 'denies every other tier, Super Users included, until a developer hands developer tools on' do
      %w[admin hr mps finance management].each do |role|
        actor = create_staff_persona(role)
        expect(described_class.new(actor, WorkflowStageCallScript).index?).to be(false)
      end
    end

    it 'denies an unauthenticated actor' do
      expect(described_class.new(nil, WorkflowStageCallScript).index?).to be(false)
    end
  end

  describe '::Scope' do
    it 'resolves the full scope for a permitted actor and none for a denied one' do
      admin = create(:user, role: 'developer')
      finance = create(:user, :finance)
      create(:workflow_stage_call_script)

      expect(described_class::Scope.new(admin, WorkflowStageCallScript.all).resolve.count).to eq(1)
      expect(described_class::Scope.new(finance, WorkflowStageCallScript.all).resolve.count).to eq(0)
    end
  end
end
