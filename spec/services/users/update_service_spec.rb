# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Users::UpdateService do
  self.use_transactional_tests = false

  around do |example|
    AuthenticationEvent.delete_all
    AuditEvent.delete_all
    RefreshToken.delete_all
    Session.delete_all
    UserModuleLevel.delete_all
    AccessControlSetting.delete_all
    User.delete_all
    ensure_staff_authorization_reference_data!
    example.run
  ensure
    AuthenticationEvent.delete_all
    AuditEvent.delete_all
    RefreshToken.delete_all
    Session.delete_all
    UserModuleLevel.delete_all
    AccessControlSetting.delete_all
    User.delete_all
  end

  def call(actor:, user:, attributes:)
    described_class.call(actor:, user:, attributes:, request_id: SecureRandom.uuid)
  end

  it 'refuses to make anyone a developer' do
    target = create(:user, role: 'executive')

    expect { call(actor: create(:user, role: 'super_user'), user: target, attributes: { role: 'developer' }) }
      .to raise_error(ValidationError)
    expect(target.reload.role).to eq('executive')
  end

  it 'refuses to change or suspend a developer account' do
    developer = create(:user, role: 'developer')
    actor = create(:user, role: 'super_user')

    expect { call(actor:, user: developer, attributes: { role: 'executive' }) }.to raise_error(ValidationError)
    expect { call(actor:, user: developer, attributes: { staff_state: 'suspended' }) }.to raise_error(ValidationError)
    expect(developer.reload).to have_attributes(role: 'developer', staff_state: 'active')
  end

  it 'revokes only the target user sessions on role change' do
    actor = create(:user, role: 'super_user')
    target = create(:user, role: 'executive')
    target_session = create(:session, user: target)
    Authentication::RefreshTokenIssuer.call(session: target_session)
    unrelated = create(:user, role: 'business_unit_admin')
    unrelated_session = create(:session, user: unrelated)
    Authentication::RefreshTokenIssuer.call(session: unrelated_session)

    result = call(actor:, user: target, attributes: { role: 'business_unit_admin' })

    expect(result.role).to eq('business_unit_admin')
    expect(target_session.reload).to be_revoked
    expect(unrelated_session.reload).not_to be_revoked
    expect(AuditEvent.where(action_code: 'staff_user_role_changed', entity_type: 'User', entity_id: target.id)).to exist
  end

  it 'revokes only the target user sessions on suspension' do
    actor = create(:user, role: 'super_user')
    target = create(:user, role: 'executive')
    target_session = create(:session, user: target)
    Authentication::RefreshTokenIssuer.call(session: target_session)
    unrelated = create(:user, role: 'business_unit_admin')
    unrelated_session = create(:session, user: unrelated)
    Authentication::RefreshTokenIssuer.call(session: unrelated_session)

    result = call(actor:, user: target, attributes: { staff_state: 'suspended' })

    expect(result.staff_state).to eq('suspended')
    expect(result).not_to be_active
    expect(target_session.reload).to be_revoked
    expect(unrelated_session.reload).not_to be_revoked
    expect(AuditEvent.where(action_code: 'staff_user_suspended', entity_type: 'User', entity_id: target.id)).to exist
  end

  it 'rejects self-suspension' do
    actor = create(:user, role: 'super_user')

    expect do
      call(actor:, user: actor, attributes: { staff_state: 'suspended' })
    end.to raise_error(ValidationError) { |error| expect(error.field).to eq('user.staff_state') }
  end

  it 'rejects suspending the final active admin' do
    actor = create(:user, role: 'super_user')

    expect do
      call(actor:, user: actor, attributes: { staff_state: 'suspended' })
    end.to raise_error(ValidationError, I18n.t('api.errors.min_active_super_users', count: 2))
  end

  it 'rejects demoting the final active admin' do
    actor = create(:user, role: 'super_user')

    expect do
      call(actor:, user: actor, attributes: { role: 'executive' })
    end.to raise_error(ValidationError, I18n.t('api.errors.min_active_super_users', count: 2))
  end

  it 'refuses demoting a Super User when it would leave fewer than the minimum' do
    actor, other = create_list(:user, 2, role: 'super_user')

    expect do
      call(actor:, user: other, attributes: { role: 'executive' })
    end.to raise_error(ValidationError, I18n.t('api.errors.min_active_super_users', count: 2))
  end

  it 'allows it when the minimum is lowered, and lowers what the demoted person handed on' do
    AccessControlSetting.current.update!(min_active_super_users: 1)
    actor, other = create_list(:user, 2, role: 'super_user')
    payments = AccessModule.find_by!(code: 'payments')
    grantee = create(:user, role: 'executive')
    grantee.module_levels.create!(access_module: payments, level: 'manage', granted_by: other)

    call(actor:, user: other, attributes: { role: 'executive' })

    expect(grantee.module_levels.find_by!(access_module: payments).level).to eq('none')
  end

  it 'prevents concurrent requests from bypassing the last-admin invariant' do
    AccessControlSetting.current.update!(min_active_super_users: 1)
    admin_a = create(:user, role: 'super_user', email: 'admin-a@example.com')
    admin_b = create(:user, role: 'super_user', email: 'admin-b@example.com')
    outcomes = Queue.new

    worker = lambda do |actor:, user:, attributes:|
      ActiveRecord::Base.connection_pool.with_connection do
        call(actor:, user:, attributes:)
        outcomes << :success
      rescue ValidationError => e
        outcomes << e.code
      end
    end

    threads = [
      Thread.new { worker.call(actor: admin_a, user: admin_b, attributes: { role: 'executive' }) },
      Thread.new { worker.call(actor: admin_b, user: admin_a, attributes: { staff_state: 'suspended' }) }
    ]
    threads.each(&:join)

    results = Array.new(2) { outcomes.pop }

    expect(results.count(:success)).to eq(1)
    expect(results.count('validation_failed')).to eq(1)
    expect(User.where(role: 'super_user', staff_state: 'active').count).to eq(1)
  end
end
