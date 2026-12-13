# frozen_string_literal: true

require 'rails_helper'
require Rails.root.join('db/migrate/20261213100000_add_bulk_document_approval_access_module')

RSpec.describe AddBulkDocumentApprovalAccessModule do
  subject(:migration) { described_class.new }

  before do
    ensure_staff_authorization_reference_data!
    ActiveRecord::Migration.suppress_messages { migration.down }
  end

  def run_up = ActiveRecord::Migration.suppress_messages { migration.up }

  def bulk_module = AccessModule.find_by(code: 'bulk_document_approval')

  it 'adds the module straight after Document approval, keeping positions unique' do
    run_up

    approval = AccessModule.find_by!(code: 'document_approval')
    expect(bulk_module).to have_attributes(position: approval.position + 1, allowed_levels: %w[write],
                                           active: true, system_defined: true)
    positions = AccessModule.pluck(:position)
    expect(positions).to eq(positions.uniq)
  end

  it 'gives it to developers and Super Users only' do
    run_up

    allowed = [Role::DEVELOPER, Role::SUPER_USER, Role::BUSINESS_UNIT_ADMIN, Role::EXECUTIVE].map do |role|
      create(:user, role:).permission?('bulk_approve_candidate_documents')
    end
    expect(allowed).to eq([true, true, false, false])
  end

  it 'changes nothing when run again, and removes everything on the way down' do
    run_up

    expect { run_up }.not_to(change do
      [AccessModule.order(:id).pluck(:code, :position), RoleModuleLevel.count, Permission.count]
    end)

    ActiveRecord::Migration.suppress_messages { migration.down }
    expect(bulk_module).to be_nil
    expect(Permission.where(code: 'bulk_approve_candidate_documents')).not_to exist
  end
end
