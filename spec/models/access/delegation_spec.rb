# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Access::Delegation do
  def qatar = @qatar ||= create(:country, code: 'team_qa')
  def oman = @oman ||= create(:country, code: 'team_om')
  def qatar_campaign = @qatar_campaign ||= create(:campaign, country: qatar)
  def oman_campaign = @oman_campaign ||= create(:campaign, country: oman)
  def developer = @developer ||= create(:user, role: 'developer')
  def super_user = @super_user ||= create(:user, role: 'super_user')

  def qatar_admin
    @qatar_admin ||= create(:user, role: 'business_unit_admin').tap do |user|
      user.country_scopes.create!(country: qatar)
    end
  end

  before { ensure_staff_authorization_reference_data! }

  def executive_on(*campaigns)
    create(:user, role: 'executive').tap do |user|
      campaigns.each { |campaign| user.campaign_scopes.create!(campaign:) }
    end
  end

  describe '#team' do
    it 'holds only people ranked below, never the person themselves' do
      peer = create(:user, role: 'super_user')
      admin = create(:user, role: 'business_unit_admin')

      expect(described_class.new(super_user).team).to include(admin)
      expect(described_class.new(super_user).team).not_to include(super_user, peer, developer)
    end

    it 'lets a developer manage every tier but no developer, themselves included' do
      other_developer = create(:user, role: 'developer')

      team = described_class.new(developer).team
      expect(team).to include(super_user, qatar_admin)
      expect(team).not_to include(developer, other_developer)
    end

    it 'shows someone covering some countries only the people sharing them, or with nothing yet' do
      qatar_executive = executive_on(qatar_campaign)
      oman_executive = executive_on(oman_campaign)
      new_executive = executive_on

      expect(described_class.new(qatar_admin).team).to include(qatar_executive, new_executive)
      expect(described_class.new(qatar_admin).team).not_to include(oman_executive)
    end
  end

  describe '#manages?' do
    it 'is false for nobody' do
      expect(described_class.new(super_user).manages?(nil)).to be(false)
    end
  end

  describe '#grants_level_on?' do
    it 'needs manage on the module, unless a developer' do
      expect(described_class.new(super_user).grants_level_on?('documents')).to be(true)
      expect(described_class.new(super_user).grants_level_on?('audit_log')).to be(false)
      expect(described_class.new(qatar_admin).grants_level_on?('documents')).to be(false)
      expect(described_class.new(developer).grants_level_on?('audit_log')).to be(true)
    end
  end

  describe '#sees_module?' do
    it 'needs some access on the module, unless a developer' do
      expect(described_class.new(super_user).sees_module?('backups')).to be(true)
      expect(described_class.new(super_user).sees_module?('audit_log')).to be(false)
      expect(described_class.new(super_user).sees_module?('developer_tools')).to be(false)
      expect(described_class.new(qatar_admin).sees_module?('settings')).to be(false)
      expect(described_class.new(developer).sees_module?('developer_tools')).to be(true)
    end
  end

  describe 'what may be given' do
    it 'is everything for staff covering all countries' do
      expect(described_class.new(super_user).grantable_countries).to include(qatar, oman)
      expect(described_class.new(super_user).grantable_campaigns).to include(qatar_campaign, oman_campaign)
    end

    it 'is their own countries and those countries’ campaigns for a Business Unit Admin' do
      expect(described_class.new(qatar_admin).grantable_countries).to contain_exactly(qatar)
      expect(described_class.new(qatar_admin).grantable_campaigns).to contain_exactly(qatar_campaign)
    end

    it 'is their own campaigns for someone covering campaigns' do
      executive = executive_on(oman_campaign)

      expect(described_class.new(executive).grantable_countries).to be_empty
      expect(described_class.new(executive).grantable_campaigns).to contain_exactly(oman_campaign)
    end
  end
end
