# frozen_string_literal: true

require 'rails_helper'
require Rails.root.join('db/migrate/20261104100000_limit_automatic_sms_and_add_manual_sms')

RSpec.describe LimitAutomaticSmsAndAddManualSms do
  subject(:migration) { described_class.new }

  let(:connection) { ActiveRecord::Base.connection }

  # The seeded test database (CI runs db:prepare) already has every SMS, including ones added by later
  # migrations that this older down would refuse, so each example starts from an empty table. The
  # example's transaction puts the rows back.
  around do |example|
    ActiveRecord::Migration.suppress_messages do
      connection.execute('DELETE FROM sms_templates')
      migration.down
      example.run
    end
  ensure
    [CandidateSmsDelivery, SmsTemplate].each(&:reset_column_information)
  end

  def enabled_codes
    connection.select_values('SELECT message_code FROM sms_templates WHERE enabled ORDER BY message_code')
  end

  it 'sends only the three agreed SMS automatically, keeps the OTP on, and adds the permission' do
    described_class::OLD_CODES.each { |code| create(:sms_template, message_code: code, enabled: true) }
    # The pre-tier roles it was written for, which the tier move later retired.
    hr, finance = %w[hr finance].map { |code| Role.find_or_create_by!(code:) { |role| role.rank = 40 } }

    migration.up

    expect(enabled_codes).to eq(%w[documents_submitted otp ticket_handover visa_issued])
    expect(connection.column_exists?(:candidate_sms_deliveries, :sent_by_id)).to be(true)
    expect(hr.permissions.pluck(:code)).to include('send_candidate_sms')
    expect(finance.permissions.pluck(:code)).not_to include('send_candidate_sms')
  end

  it 'reverses cleanly' do
    migration.up
    migration.down

    expect(connection.column_exists?(:candidate_sms_deliveries, :sent_by_id)).to be(false)
    expect(Permission.exists?(code: 'send_candidate_sms')).to be(false)
    migration.up
  end
end
