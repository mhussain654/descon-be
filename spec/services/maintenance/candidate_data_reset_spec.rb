# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Maintenance::CandidateDataReset do
  before { ensure_staff_authorization_reference_data! }

  let(:confirmation) { described_class::CONFIRMATION }

  describe '.call' do
    it 'removes candidates, their records, files and audit entries, keeping staff, campaigns and other audit' do
      developer = create(:user, role: 'developer')
      admin = create(:user, role: 'super_user')
      session = create(:session, user: admin)
      campaign = create(:campaign)
      document_blob_id = create(:candidate_document).files.first.file.blob.id
      create(:payment)
      candidate_audit = create(:audit_event)
      staff_audit = AuditEvent.create!(actor: developer, entity_type: 'Role', entity_id: 1,
                                       action_code: 'role_permissions_update', occurred_at: Time.current)

      described_class.call(confirmation:)

      expect([Candidate, CandidateAssignment, CandidateDocument, CandidateDocumentFile, Payment].map(&:count))
        .to all(eq(0))
      expect(ActiveStorage::Blob.exists?(document_blob_id)).to be(false)
      expect(AuditEvent.exists?(candidate_audit.id)).to be(false)
      expect(AuditEvent.exists?(staff_audit.id)).to be(true)
      expect(User.where(id: [developer.id, admin.id]).count).to eq(2)
      expect(Session.exists?(session.id)).to be(true)
      expect(Campaign.exists?(campaign.id)).to be(true)
    end

    it 'refuses without the confirmation word, deleting nothing' do
      create(:candidate)

      expect { described_class.call(confirmation: 'yes') }.to raise_error(described_class::NotAllowedError)
      expect(Candidate.count).to be_positive
    end
  end

  describe '.preview' do
    it 'counts what a run would delete without changing anything' do
      create(:candidate)

      summary = described_class.preview

      expect(summary.table_counts.fetch('candidates')).to eq(Candidate.count)
      expect(Candidate.count).to be_positive
    end
  end

  it 'leaves no kept table pointing at a purged one, so a new candidate table always gets a decision' do
    expect(described_class.new.kept_tables_referencing_purged).to eq([])
  end
end
