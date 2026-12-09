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
