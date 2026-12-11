# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::BulkStageUpdatePolicy do
  before { ensure_staff_authorization_reference_data! }

  def actions(user)
    policy = described_class.new(user, BulkStageUpdate)
    %i[index? show? candidates? preview? create?].index_with { |action| policy.public_send(action) }
  end

  it 'lets a developer look and move' do
    expect(actions(create(:user, role: Role::DEVELOPER)).values).to all(be(true))
  end

  it 'keeps it from every tier until a developer hands it on' do
    [Role::SUPER_USER, Role::BUSINESS_UNIT_ADMIN, Role::EXECUTIVE].each do |role|
      expect(actions(create(:user, role:)).values).to all(be(false))
    end
  end

  it 'shows only the history at read' do
    expect(actions(staff_with_bulk_stage_updates('read')))
      .to eq(index?: true, show?: true, candidates?: false, preview?: false, create?: false)
  end

  it 'needs workflow write as well to move' do
    user = staff_with_bulk_stage_updates('write')
    user.module_levels.create!(access_module: AccessModule.find_by!(code: 'workflow_status'), level: 'read')

    expect(actions(user.reload)).to include(create?: false, index?: true)
  end

  describe described_class::Scope do
    it 'shows batches only to someone who may look at them' do
      batch = BulkStageUpdate.create!(created_by: create(:user, role: Role::DEVELOPER),
                                      from_stage_code: 'medical_appointment', to_stage_code: 'medical_fit',
                                      candidate_count: 1, request_id: 'r-1')

      expect(described_class.new(staff_with_bulk_stage_updates('read'),
                                 BulkStageUpdate).resolve).to contain_exactly(batch)
      expect(described_class.new(create(:user, role: Role::SUPER_USER), BulkStageUpdate).resolve).to be_empty
    end
  end
end
