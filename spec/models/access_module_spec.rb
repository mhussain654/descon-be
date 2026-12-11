# frozen_string_literal: true

require 'rails_helper'

RSpec.describe AccessModule, type: :model do
  subject(:access_module) { build(:access_module) }

  it { is_expected.to have_many(:role_module_levels).dependent(:restrict_with_exception) }
  it { is_expected.to have_many(:user_module_levels).dependent(:restrict_with_exception) }
  it { is_expected.to validate_uniqueness_of(:code) }

  it_behaves_like 'a localized reference model' do
    let(:record) { build(:access_module, code: 'audit_log') }
    let(:expected_english_name) { 'Audit log' }
    let(:expected_urdu_name) { 'آڈٹ لاگ' }
  end

  describe 'allowed levels' do
    it 'accepts any of the grantable levels' do
      access_module.allowed_levels = %w[read manage]

      expect(access_module).to be_valid
    end

    it 'refuses none, since a module must offer something to grant' do
      access_module.allowed_levels = %w[none read]

      expect(access_module).not_to be_valid
      expect(access_module.errors[:allowed_levels]).to be_present
    end

    it 'refuses an empty list' do
      access_module.allowed_levels = []

      expect(access_module).not_to be_valid
    end

    it 'is also enforced by the database' do
      access_module.save!

      sql = "UPDATE access_modules SET allowed_levels = ARRAY['approve'] WHERE id = #{access_module.id}"

      expect { ActiveRecord::Base.connection.execute(sql) }
        .to raise_error(ActiveRecord::StatementInvalid, /access_modules_allowed_levels/)
    end
  end

  describe '#allows?' do
    it 'is true only for levels the module offers' do
      access_module.allowed_levels = %w[read]

      expect([access_module.allows?(:read), access_module.allows?('write')]).to eq([true, false])
    end
  end

  describe 'system modules' do
    let(:system_module) { create(:access_module, system_defined: true) }

    it 'keeps its code' do
      system_module.code = 'renamed'

      expect(system_module).not_to be_valid
      expect(system_module.errors[:base]).to be_present
    end

    it 'lets a developer change its levels, order and whether it is in use' do
      system_module.assign_attributes(allowed_levels: %w[read], position: 1, active: false)

      expect(system_module).to be_valid
    end

    it 'cannot be destroyed' do
      expect(system_module.destroy).to be(false)
    end
  end

  it 'names every system module in English and Urdu' do
    locales = %i[en ur]
    described_class::SYSTEM_MODULES.each do |definition|
      locales.each do |locale|
        expect(I18n.t("reference_data.access_modules.#{definition.fetch(:code)}", locale:, default: nil))
          .to be_present, "#{definition.fetch(:code)} has no #{locale} name"
      end
    end
  end

  it 'lists only grantable levels and a default for known tiers in SYSTEM_MODULES' do
    described_class::SYSTEM_MODULES.each do |definition|
      expect(definition.fetch(:allowed_levels) - Access::Level::GRANTABLE).to be_empty
      expect(definition.fetch(:defaults).keys - %i[super_user business_unit_admin executive]).to be_empty
    end
  end
end
