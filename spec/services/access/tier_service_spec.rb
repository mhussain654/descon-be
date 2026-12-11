# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Access::TierService do
  before { ensure_staff_authorization_reference_data! }

  def developer = @developer ||= create(:user, role: 'developer')
  def tier(code) = Role.find_by!(code:)

  def change(role: nil, **attributes)
    described_class.call(actor: developer, request_id: 'request-1', role:, attributes:)
  end

  def expect_refused(field, message_key = 'validation_failed', &)
    expect(&).to raise_error(ValidationError) do |error|
      expect(error.field).to eq(field)
      expect(error.message).to eq(I18n.t("api.errors.#{message_key}"))
    end
  end

  describe 'adding a tier' do
    it 'creates it below the developer, with its own names, and audits it' do
      role = change(code: ' Team_Lead ', name_en: 'Team lead', name_ur: 'ٹیم لیڈ', rank: 50, scope_kind: 'countries')

      expect(role).to have_attributes(code: 'team_lead', rank: 50, scope_kind: 'countries', active: true,
                                      system_defined: false)
      expect(role.name_for(locale: :en)).to eq('Team lead')
      expect(role.name_for(locale: :ur)).to eq('ٹیم لیڈ')
      event = AuditEvent.find_by!(action_code: 'staff_tier_created')
      expect(event.metadata).to include('code' => 'team_lead',
                                        'after' => include('rank' => 50,
                                                           'name_en' => 'Team lead'))
    end

    it 'needs an English name' do
      expect_refused('tier.name_en') { change(code: 'team_lead', rank: 50, scope_kind: 'campaigns') }
    end

    it 'refuses a rank another active tier holds, or one at or above the developer' do
      expect_refused('tier.rank', 'rank_taken') { change(code: 'team_lead', name_en: 'Lead', rank: 60) }
      expect_refused('tier.rank') { change(code: 'team_lead', name_en: 'Lead', rank: 100) }
      expect_refused('tier.rank') { change(code: 'team_lead', name_en: 'Lead', rank: 0) }
    end
  end

  describe 'changing a tier' do
    it 'renames a built-in tier, moves its rank and scope kind, and audits only what changed' do
      role = change(role: tier('executive'), name_en: 'Officer', rank: 45, scope_kind: 'countries')

      expect(role.name_for(locale: :en)).to eq('Officer')
      expect(role.name_for(locale: :ur)).to eq(I18n.t('reference_data.roles.executive', locale: :ur))
      event = AuditEvent.find_by!(action_code: 'staff_tier_changed')
      expect(event.metadata).to include('before' => { 'name_en' => nil, 'rank' => 40, 'scope_kind' => 'campaigns' },
                                        'after' => { 'name_en' => 'Officer', 'rank' => 45,
                                                     'scope_kind' => 'countries' })
    end

    it 'records nothing when nothing changed' do
      change(role: tier('executive'), rank: 40)

      expect(AuditEvent.where(action_code: 'staff_tier_changed')).to be_empty
    end

    it 'keeps the developer tier as it is' do
      expect_refused('tier', 'developer_tier_locked') { change(role: tier('developer'), rank: 99) }
    end

    it 'switches a tier off only once nobody active or invited holds it' do
      create(:user, role: 'executive')
      expect_refused('tier.active', 'tier_in_use') { change(role: tier('executive'), active: false) }

      User.where(role: 'executive').find_each { |user| user.update!(staff_state: 'suspended', active: false) }
      expect(change(role: tier('executive'), active: false)).not_to be_active
    end
  end
end
