# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::AccessControlPolicy do
  before { ensure_staff_authorization_reference_data! }

  it 'lets a developer see and change access control' do
    policy = described_class.new(create(:user, role: 'developer'), :access_control)

    expect([policy.show?, policy.update?]).to all(be(true))
  end

  it 'keeps it from a Super User even when handed developer tools' do
    super_user = create(:user, role: 'super_user')
    super_user.module_levels.create!(access_module: AccessModule.find_by!(code: 'developer_tools'), level: 'manage')

    expect(described_class.new(super_user, :access_control).update?).to be(false)
  end

  it 'keeps it from a suspended developer' do
    developer = create(:user, role: 'developer')
    developer.update!(staff_state: 'suspended', active: false)

    expect(described_class.new(developer, :access_control).show?).to be(false)
  end
end
