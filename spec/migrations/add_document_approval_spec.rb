# frozen_string_literal: true

require 'rails_helper'
require Rails.root.join('db/migrate/20261212120000_add_document_approval')

RSpec.describe AddDocumentApproval do
  subject(:migration) { described_class.new }

  let(:connection) { ActiveRecord::Base.connection }

  after { reset_columns }

  def run(direction)
    ActiveRecord::Migration.suppress_messages { migration.public_send(direction) }
    reset_columns
  end

  def reset_columns = [CandidateDocument, AppFeatureSetting].each(&:reset_column_information)

  it 'adds the checked columns, the switch (off) and the permissions, and takes them away again' do
    ensure_staff_authorization_reference_data!
    run(:down)

    expect(connection.column_exists?(:candidate_documents, :checked_at)).to be(false)
    expect(Permission.where(code: described_class::PERMISSION_CODES)).to be_empty

    run(:up)

    expect(connection.column_exists?(:candidate_documents, :checked_by_id)).to be(true)
    expect(Permission.where(code: described_class::PERMISSION_CODES).count).to eq(4)
    expect(AppFeatureSetting.new.document_approval_enabled).to be(false)
  end

  it 'refuses a check without the person who made it' do
    document = create(:candidate_document)

    expect { document.update_columns(checked_at: Time.current) } # rubocop:disable Rails/SkipsModelValidations
      .to raise_error(ActiveRecord::StatementInvalid, /candidate_documents_checked_consistency/)
  end
end
