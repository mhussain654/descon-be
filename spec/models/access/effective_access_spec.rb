# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Access::EffectiveAccess do
  subject(:access) { described_class.new(user) }

  let(:user) { create(:user, role: 'executive') }
  let(:role) { user.staff_role }
  let(:documents) { create(:access_module, allowed_levels: %w[read write manage]) }
  let(:payments) { create(:access_module, allowed_levels: %w[read write manage]) }
  let(:audit_log) { create(:access_module, allowed_levels: %w[read]) }

  # Starts each example from a role with no levels, whatever the test
  # database was seeded with (rolled back with the example).
  before { RoleModuleLevel.where(role:).delete_all }

  def grant_role(access_module, level) = create(:role_module_level, role:, access_module:, level:)

  def grant_user(access_module, level) = create(:user_module_level, user:, access_module:, level:)

  describe '#levels' do
    it "takes the role's defaults" do
      grant_role(documents, 'write')

      expect(access.levels).to eq(documents.code => 'write')
    end

    it "lets the user's own level replace the role's, up or down" do
      grant_role(documents, 'write')
      grant_role(payments, 'read')
      grant_user(documents, 'read')
      grant_user(payments, 'manage')

      expect(access.levels).to eq(documents.code => 'read', payments.code => 'manage')
    end

    it 'drops a module the user was given none on' do
      grant_role(documents, 'write')
      grant_user(documents, 'none')

      expect(access.levels).to eq({})
    end

    it 'ignores modules that are not in use' do
      grant_role(documents, 'write')
      documents.update!(active: false)

      expect(access.levels).to eq({})
    end

    it 'counts a stored level the module no longer offers as the next lower one' do
      grant_role(documents, 'manage')
      documents.update!(allowed_levels: %w[read write])

      expect(access.level(documents.code)).to eq('write')
    end

    it 'holds nothing for a suspended account' do
      grant_role(documents, 'write')
      user.update!(staff_state: 'suspended')

      expect(access.levels).to eq({})
    end

    it 'holds nothing when the role itself is switched off' do
      grant_role(documents, 'write')
      role.update!(active: false)

      expect(described_class.new(user.reload).levels).to eq({})
    end

    it 'loads once per instance' do
      grant_role(documents, 'write')
      access.at_least?(documents.code, :read)
      queries = []
      counter = ->(*, payload) { queries << payload[:sql] unless payload[:name] == 'SCHEMA' }

      ActiveSupport::Notifications.subscribed(counter, 'sql.active_record') do
        access.at_least?(documents.code, :write)
        access.levels
      end

      expect(queries).to be_empty
    end
  end

  describe '#at_least?' do
    before do
      grant_role(documents, 'write')
      grant_role(audit_log, 'read')
    end

    it 'includes every level below the one held' do
      expect([access.at_least?(documents.code, :read), access.at_least?(documents.code, :write)]).to eq([true, true])
    end

    it 'is false above the level held' do
      expect(access.at_least?(documents.code, :manage)).to be(false)
    end

    it 'is false for a level the module does not offer, however high the user is' do
      grant_user(audit_log, 'read')

      expect(access.at_least?(audit_log.code, :write)).to be(false)
    end

    it 'is false for an unknown module or level' do
      expect([access.at_least?('nothing_here', :read), access.at_least?(documents.code, :none)]).to eq([false, false])
    end
  end

  describe 'scope' do
    it "takes the role's kind by default" do
      expect([access.scope_kind, access.all_countries?]).to eq(['campaigns', false])

      role.update!(scope_kind: 'all')
      expect([described_class.new(user.reload).scope_kind,
              described_class.new(user).all_countries?]).to eq(['all', true])
    end

    it "uses the user's own kind over the role's" do
      role.update!(scope_kind: 'countries')
      user.update!(scope_kind: 'campaigns')

      expect(access.scope_kind).to eq('campaigns')
    end

    it 'lists the countries of a countries-scoped user' do
      country = create(:country)
      create(:user_country_scope, user:, country:)
      user.update!(scope_kind: 'countries')

      expect([access.all_countries?, access.country_ids, access.campaign_ids]).to eq([false, [country.id], []])
    end

    it 'lists the campaigns of a campaigns-scoped user' do
      campaign = create(:campaign)
      create(:user_campaign_scope, user:, campaign:)
      user.update!(scope_kind: 'campaigns')

      expect([access.campaign_ids, access.country_ids]).to eq([[campaign.id], []])
    end
  end
end
