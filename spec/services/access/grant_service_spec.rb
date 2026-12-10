# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Access::GrantService do
  def qatar = @qatar ||= create(:country, code: 'grant_qa')
  def oman = @oman ||= create(:country, code: 'grant_om')
  def qatar_campaign = @qatar_campaign ||= create(:campaign, country: qatar)
  def oman_campaign = @oman_campaign ||= create(:campaign, country: oman)
  def super_user = @super_user ||= create(:user, role: 'super_user')

  def qatar_admin
    @qatar_admin ||= create(:user, role: 'business_unit_admin').tap do |user|
      user.country_scopes.create!(country: qatar)
    end
  end

  def executive = @executive ||= create(:user, role: 'executive')

  before { ensure_staff_authorization_reference_data! }

  def grant(actor: super_user, user: executive, **changes)
    described_class.call(actor:, user:, request_id: 'request-1', changes:)
  end

  def level_of(user, module_code)
    user.module_levels.joins(:access_module).find_by(access_modules: { code: module_code })
  end

  describe 'module levels' do
    it 'sets a level, records who set it and audits the change' do
      grant(levels: { 'payments' => 'write' })

      record = level_of(executive, 'payments')
      expect([record.level, record.granted_by]).to eq(['write', super_user])
      expect(executive.reload.permission?('manage_payments')).to be(true)
      event = AuditEvent.find_by!(action_code: 'staff_access_level_changed', entity_id: executive.id)
      expect(event.metadata).to include('before' => { 'module' => 'payments', 'level' => nil },
                                        'after' => { 'module' => 'payments', 'level' => 'write' })
    end

    it 'takes a module away with none, and puts it back to the tier default with nil' do
      grant(levels: { 'documents' => 'none' })
      expect(executive.reload.permission?('manage_candidate_documents')).to be(false)

      grant(levels: { 'documents' => nil })
      expect(level_of(executive, 'documents')).to be_nil
      expect(executive.reload.permission?('manage_candidate_documents')).to be(true)
    end

    it 'changes and audits nothing when the level is already set' do
      grant(levels: { 'payments' => 'read' })

      expect { grant(levels: { 'payments' => 'read' }) }.not_to change(AuditEvent, :count)
    end

    it 'refuses a level the module does not offer, and an unknown module' do
      expect { grant(levels: { 'payments' => 'delete' }) }.to raise_error(ValidationError)
      expect { grant(levels: { 'time_travel' => 'read' }) }.to raise_error(ValidationError)
    end

    it 'refuses a module the actor does not manage, changing nothing' do
      expect { grant(levels: { 'documents' => 'read', 'audit_log' => 'read' }) }.to raise_error(ForbiddenError)
      expect(level_of(executive, 'documents')).to be_nil
    end

    it 'refuses someone the actor does not manage' do
      expect { grant(actor: qatar_admin, user: super_user, levels: { 'payments' => 'read' }) }
        .to raise_error(ForbiddenError)
    end
  end

  describe 'countries and campaigns' do
    it 'replaces an Executive’s campaigns and audits each one given or taken away' do
      executive.campaign_scopes.create!(campaign: oman_campaign)

      grant(campaign_ids: [qatar_campaign.public_id])

      expect(executive.campaign_scopes.map(&:campaign)).to contain_exactly(qatar_campaign)
      expect(AuditEvent.where(entity_id: executive.id).pluck(:action_code))
        .to contain_exactly('staff_scope_granted', 'staff_scope_removed')
    end

    it 'lets a Business Unit Admin give only their own countries’ campaigns, keeping the others' do
      second_qatar_campaign = create(:campaign, country: qatar)
      executive.campaign_scopes.create!(campaign: oman_campaign)
      executive.campaign_scopes.create!(campaign: qatar_campaign)

      grant(actor: qatar_admin, campaign_ids: [second_qatar_campaign.public_id])
      expect(executive.campaign_scopes.map(&:campaign)).to contain_exactly(second_qatar_campaign, oman_campaign)

      expect { grant(actor: qatar_admin, campaign_ids: [oman_campaign.public_id]) }
        .to raise_error(ValidationError) { |error| expect(error.field).to eq('access.campaign_ids') }
    end

    it 'sets a Business Unit Admin’s countries' do
      admin = create(:user, role: 'business_unit_admin')

      grant(user: admin, country_codes: [qatar.code.upcase, oman.code])

      expect(admin.country_scopes.map(&:country)).to contain_exactly(qatar, oman)
    end

    it 'refuses countries for someone whose access is set by campaigns' do
      expect { grant(country_codes: [qatar.code]) }
        .to raise_error(ValidationError) { |error| expect(error.field).to eq('access.country_codes') }
    end
  end

  describe 'scope kind' do
    def developer = @developer ||= create(:user, role: 'developer')

    it 'lets a developer switch someone to countries, then back to their tier’s kind, auditing each' do
      grant(actor: developer, scope_kind: 'countries', country_codes: [qatar.code])

      expect(executive.reload.scope_kind).to eq('countries')
      expect(executive.country_scopes.map(&:country)).to eq([qatar])

      grant(actor: developer, scope_kind: nil)
      expect(executive.reload.scope_kind).to be_nil
      expect(AuditEvent.where(action_code: 'staff_scope_kind_changed').order(:id).pluck(:metadata).pluck('after'))
        .to eq([{ 'scope_kind' => 'countries' }, { 'scope_kind' => nil }])
    end

    it 'is a developer’s alone' do
      expect { grant(scope_kind: 'all') }
        .to raise_error(ForbiddenError, I18n.t('api.errors.scope_kind_developer_only'))
    end

    it 'refuses an unknown kind' do
      expect { grant(actor: developer, scope_kind: 'planet') }
        .to raise_error(ValidationError) { |error| expect(error.field).to eq('access.scope_kind') }
    end
  end

  describe 'cascade removal' do
    it 'lowers what the person handed on when their own level drops' do
      admin = create(:user, role: 'business_unit_admin')
      grant(user: admin, levels: { 'documents' => 'manage' })
      handed_on = create(:user, role: 'executive').module_levels
                                                  .create!(access_module: AccessModule.find_by!(code: 'documents'),
                                                           level: 'manage', granted_by: admin)

      grant(user: admin, levels: { 'documents' => 'read' })

      expect(handed_on.reload.level).to eq('read')
    end
  end
end
