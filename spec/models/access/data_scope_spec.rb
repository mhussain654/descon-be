# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Access::DataScope do
  def pakistan = @pakistan ||= create(:country, code: 'scope_pk')
  def oman = @oman ||= create(:country, code: 'scope_om')
  def pakistan_campaign = @pakistan_campaign ||= create(:campaign, country: pakistan)
  def oman_campaign = @oman_campaign ||= create(:campaign, country: oman)

  def pakistan_assignment
    @pakistan_assignment ||= create(:candidate_assignment, country: pakistan, campaign: pakistan_campaign)
  end

  def oman_assignment = @oman_assignment ||= create(:candidate_assignment, country: oman, campaign: oman_campaign)
  def unassigned_candidate = @unassigned_candidate ||= create(:candidate)

  def super_user = @super_user ||= create(:user, role: 'super_user')

  def country_admin
    @country_admin ||= create(:user, role: 'business_unit_admin').tap do |user|
      user.country_scopes.create!(country: pakistan)
    end
  end

  def campaign_executive
    @campaign_executive ||= create(:user, role: 'executive').tap do |user|
      user.campaign_scopes.create!(campaign: oman_campaign)
    end
  end

  before do
    ensure_staff_authorization_reference_data!
    pakistan_assignment
    oman_assignment
    unassigned_candidate
    AppFeatureSetting.current.update!(access_scoping_enabled: true)
  end

  def candidates_for(user) = described_class.new(user).candidates(Candidate.all)

  describe '#candidates' do
    it 'leaves everything to staff who cover all countries' do
      expect(candidates_for(super_user)).to include(pakistan_assignment.candidate, oman_assignment.candidate,
                                                    unassigned_candidate)
    end

    it 'keeps a Business Unit Admin to candidates in their countries' do
      expect(candidates_for(country_admin)).to contain_exactly(pakistan_assignment.candidate)
    end

    it 'keeps an Executive to candidates in their campaigns' do
      expect(candidates_for(campaign_executive)).to contain_exactly(oman_assignment.candidate)
    end

    it 'follows the candidate to their latest assignment' do
      create(:candidate_assignment, candidate: pakistan_assignment.candidate, country: oman, campaign: oman_campaign)

      expect(candidates_for(country_admin)).to be_empty
      expect(candidates_for(campaign_executive)).to include(pakistan_assignment.candidate)
    end

    it 'shows nothing to a narrowed person who covers nothing yet' do
      expect(candidates_for(create(:user, role: 'executive'))).to be_empty
    end

    it 'uses a scope kind set on the person over their role' do
      country_admin.update!(scope_kind: 'all')

      expect(candidates_for(country_admin.reload)).to include(oman_assignment.candidate)
    end

    it 'narrows nothing while the App Settings switch is off' do
      AppFeatureSetting.current.update!(access_scoping_enabled: false)

      expect(candidates_for(campaign_executive)).to include(pakistan_assignment.candidate, unassigned_candidate)
    end

    it 'narrows nothing without a user' do
      expect(described_class.new(nil)).not_to be_narrowed
    end
  end

  describe '#assignment_records and #candidate_records' do
    it 'keeps records by their candidate' do
      pakistan_payment = create(:payment, candidate_assignment: pakistan_assignment)
      create(:payment, candidate_assignment: oman_assignment)

      expect(described_class.new(country_admin).assignment_records(Payment.all)).to contain_exactly(pakistan_payment)
    end

    it 'drops records about no candidate once narrowed' do
      kept = create(:audit_event, candidate_assignment: oman_assignment)
      create(:audit_event, candidate_assignment: nil, candidate: nil, entity_type: 'User', entity_id: super_user.id)

      expect(described_class.new(campaign_executive).candidate_records(AuditEvent.all)).to contain_exactly(kept)
      expect(described_class.new(super_user).candidate_records(AuditEvent.all).count).to eq(2)
    end
  end

  describe '#campaigns and #campaign_records' do
    it 'lists only covered campaigns, never the Test campaign' do
      create(:campaign, :test).save!

      expect(described_class.new(country_admin).campaigns(Campaign.all)).to contain_exactly(pakistan_campaign)
      expect(described_class.new(campaign_executive).campaigns(Campaign.all)).to contain_exactly(oman_campaign)
    end

    it 'keeps records in covered campaigns and, given an owner, the person’s own' do
      covered = create(:candidate_import_batch, campaign: pakistan_campaign)
      own = create(:candidate_import_batch, campaign: nil, actor: country_admin)
      create(:candidate_import_batch, campaign: oman_campaign)
      scope = described_class.new(country_admin)

      expect(scope.campaign_records(CandidateImportBatch.all)).to contain_exactly(covered)
      expect(scope.campaign_records(CandidateImportBatch.all, owner: :actor)).to contain_exactly(covered, own)
    end
  end

  describe '#own_records' do
    it 'keeps a narrowed person to what they made' do
      mine = create(:bulk_sms_batch, created_by: campaign_executive)
      create(:bulk_sms_batch)

      expect(described_class.new(campaign_executive).own_records(BulkSmsBatch.all, owner: :created_by))
        .to contain_exactly(mine)
      expect(described_class.new(super_user).own_records(BulkSmsBatch.all, owner: :created_by).count).to eq(2)
    end
  end

  describe '#covers_placement?' do
    it 'allows a Business Unit Admin only their countries' do
      scope = described_class.new(country_admin)

      expect(scope.covers_placement?(country: pakistan, campaign: nil)).to be(true)
      expect(scope.covers_placement?(country: oman, campaign: oman_campaign)).to be(false)
    end

    it 'allows an Executive only their campaigns' do
      scope = described_class.new(campaign_executive)

      expect(scope.covers_placement?(country: oman, campaign: oman_campaign)).to be(true)
      expect(scope.covers_placement?(country: oman, campaign: nil)).to be(false)
      expect(scope.covers_campaign?(pakistan_campaign)).to be(false)
    end

    it 'allows anything to staff who cover all countries' do
      expect(described_class.new(super_user).covers_placement?(country: oman, campaign: nil)).to be(true)
      expect(described_class.new(super_user).covers_campaign?(nil)).to be(true)
    end
  end
end
