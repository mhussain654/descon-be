# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::DocumentSubmissionPolicy do
  before do
    ensure_staff_authorization_reference_data!
  end

  it 'allows only roles with active manage_candidate_documents permission' do
    %w[admin hr mps].each do |role|
      expect(described_class.new(create_staff_persona(role), CandidateDocumentSubmission).index?).to be(true)
    end

    %w[finance management].each do |role|
      expect(described_class.new(create_staff_persona(role), CandidateDocumentSubmission).index?).to be(false)
    end
  end

  it 'denies inactive users, inactive roles, and a switched-off module' do
    actor = create(:user, role: 'super_user')
    actor.update!(active: false)
    expect(described_class.new(actor, CandidateDocumentSubmission).index?).to be(false)

    actor = create(:user, role: 'super_user')
    actor.staff_role.update!(active: false)
    expect(described_class.new(actor, CandidateDocumentSubmission).index?).to be(false)

    deactivate_module_for!('manage_candidate_documents')
    expect(described_class.new(create(:user, role: 'super_user'), CandidateDocumentSubmission).index?).to be(false)
  end
end
