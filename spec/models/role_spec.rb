# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Role, type: :model do
  subject(:role) { build(:role) }

  it { is_expected.to have_many(:users).with_foreign_key(:role).with_primary_key(:code) }
  it { is_expected.to have_many(:role_permissions).dependent(:destroy) }
  it { is_expected.to have_many(:permissions).through(:role_permissions) }
  it { is_expected.to have_many(:module_levels).class_name('RoleModuleLevel').dependent(:destroy) }
  it { is_expected.to validate_uniqueness_of(:code) }
  it { is_expected.to validate_inclusion_of(:scope_kind).in_array(Role::SCOPE_KINDS) }

  describe '#name_for' do
    it 'prefers the names a developer gave over the built-in translation' do
      role = described_class.new(code: 'executive', name_en: 'Officer')

      expect(role.name_for(locale: :en)).to eq('Officer')
      expect(role.name_for(locale: :ur)).to eq(I18n.t('reference_data.roles.executive', locale: :ur))
    end

    it 'falls back to the English name, then the code, for an added tier' do
      expect(described_class.new(code: 'team_lead', name_en: 'Team lead').name_for(locale: :ur)).to eq('Team lead')
      expect(described_class.new(code: 'team_lead').name_for(locale: :en)).to eq('Team lead')
    end
  end

  it 'keeps active ranks unique' do
    ensure_staff_authorization_reference_data!

    expect(described_class.new(code: 'second_executive', rank: 40)).not_to be_valid
    expect(described_class.new(code: 'second_executive', rank: 40, active: false)).to be_valid
  end

  it 'lets roles outside the hierarchy share rank 0' do
    create(:role, code: 'unranked_one', rank: 0)

    expect(build(:role, code: 'unranked_two', rank: 0)).to be_valid
  end

  it 'reaches every country unless told otherwise' do
    expect(described_class.new.scope_kind).to eq('all')
  end

  it_behaves_like 'a localized reference model' do
    let(:record) { build(:role, code: 'super_user') }
    let(:expected_english_name) { 'Super User' }
    let(:expected_urdu_name) { 'سپر یوزر' }
  end

  def system_role_for(code)
    Role.find_or_initialize_by(code:).tap do |system_role|
      system_role.system_defined = true
      system_role.active = true
      system_role.save! if system_role.new_record?
    end
  end

  it 'prevents mutating system-defined role codes' do
    system_role = system_role_for('executive')

    system_role.code = 'changed'

    expect(system_role).not_to be_valid
    expect(system_role.errors[:base]).to be_present
  end

  it 'prevents changing system-defined roles to non-system-defined' do
    system_role = system_role_for('business_unit_admin')

    system_role.system_defined = false

    expect(system_role).not_to be_valid
    expect(system_role.errors[:base]).to be_present
  end

  it 'prevents destroying system-defined roles' do
    system_role = create(:role, code: 'system_test_role', system_defined: true)

    expect(system_role.destroy).to be(false)
  end
end
