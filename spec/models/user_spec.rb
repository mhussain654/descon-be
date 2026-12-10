# frozen_string_literal: true

require 'rails_helper'

RSpec.describe User, type: :model do
  subject(:user) { build(:user) }

  it do
    expect(user).to belong_to(:staff_role)
      .class_name('Role')
      .with_foreign_key(:role)
      .with_primary_key(:code)
      .optional
  end

  it { is_expected.to have_many(:sessions).dependent(:destroy) }
  it { is_expected.to have_many(:module_levels).class_name('UserModuleLevel').dependent(:destroy) }
  it { is_expected.to have_many(:country_scopes).class_name('UserCountryScope').dependent(:destroy) }
  it { is_expected.to have_many(:campaign_scopes).class_name('UserCampaignScope').dependent(:destroy) }
  it { is_expected.to validate_inclusion_of(:scope_kind).in_array(Role::SCOPE_KINDS).allow_nil }
  it { is_expected.to validate_uniqueness_of(:public_id) }

  # Not :nullify -- both associations are ImmutableRecord (append-only), and
  # :nullify is a bulk UPDATE that bypasses ImmutableRecord's before_update
  # guard entirely, silently erasing audit-trail attribution.
  it {
    expect(user).to have_many(:acted_stage_histories).class_name('CandidateStageHistory')
                                                     .dependent(:restrict_with_exception)
  }

  it { is_expected.to have_many(:audit_events).dependent(:restrict_with_exception) }

  it 'refuses to destroy a user with recorded audit events/stage-history actions, instead of silently erasing them' do
    actor = create(:user)
    candidate = create(:candidate)
    AuditEvent.create!(actor:, entity_type: 'Candidate', entity_id: candidate.id, action_code: 'candidate_created',
                       occurred_at: Time.current)

    expect { actor.destroy! }.to raise_error(ActiveRecord::DeleteRestrictionError)
    expect(AuditEvent.where(actor:)).to exist
  end

  it 'assigns a public_id on create' do
    user.public_id = nil

    user.validate

    expect(user.public_id).to be_present
  end

  it 'normalizes email addresses' do
    user.email = ' ADMIN@EXAMPLE.COM '
    user.validate

    expect(user.email).to eq('admin@example.com')
  end

  it 'sees staff roles at or below its own level' do
    ensure_staff_authorization_reference_data!
    Role.where.not(code: Role::SYSTEM_ROLES.map { |role| role.fetch(:code) }).find_each { |role| role.update!(active: false) }

    expect(build(:user, role: 'developer').visible_staff_role_codes)
      .to match_array(%w[developer super_user business_unit_admin executive])
    expect(build(:user, role: 'super_user').visible_staff_role_codes)
      .to match_array(%w[super_user business_unit_admin executive])
    expect(build(:user, role: 'executive').visible_staff_role_codes).to eq(%w[executive])
  end

  it 'answers permission checks through the module levels of the role' do
    ensure_staff_authorization_reference_data!
    user = create(:user, role: 'executive')

    expect(user.permission?('manage_candidates')).to be(true)
    expect(user.permission?('view_payments')).to be(false)
    expect(user.permission?('unknown_permission')).to be(false)
  end

  it 'lets the person own level override the role default, either way' do
    ensure_staff_authorization_reference_data!
    user = create(:user, role: 'executive', module_levels_by_code: { payments: 'write', candidates: 'none' })

    expect(user.permission?('manage_payments')).to be(true)
    expect(user.permission?('record_manual_payment')).to be(false)
    expect(user.permission?('view_candidates')).to be(false)
  end

  it 'lists the permission codes its module levels grant, sorted' do
    ensure_staff_authorization_reference_data!
    codes = create(:user, role: 'executive').effective_permission_codes

    expect(codes).to eq(codes.sort)
    expect(codes).to include('view_candidates', 'manage_workflow')
    expect(codes).not_to include('view_payments', 'manage_staff_users')
  end

  it 'forgets its cached access on reload' do
    ensure_staff_authorization_reference_data!
    user = create(:user, role: 'executive')
    expect(user.permission?('view_payments')).to be(false)

    UserModuleLevel.create!(user:, access_module: AccessModule.find_by!(code: 'payments'), level: 'read')

    expect(user.reload.permission?('view_payments')).to be(true)
  end

  it 'has no staff rank without a role' do
    expect(described_class.new(role: nil).role_level).to eq(0)
  end

  it 'syncs staff_state from the active flag when callers suspend a user directly' do
    user.active = false
    user.validate

    expect(user.staff_state).to eq('suspended')
  end

  it 'syncs the active flag from staff_state for invited users' do
    user.staff_state = 'invited'
    user.validate

    expect(user.active).to be(false)
  end
end
