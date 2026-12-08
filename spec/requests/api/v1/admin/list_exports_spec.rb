# frozen_string_literal: true

require 'rails_helper'
require 'csv'

RSpec.describe 'API V1 Admin list CSV exports', type: :request do
  include BulkCallHelpers
  include BulkSmsHelpers

  before do
    ensure_staff_authorization_reference_data!
    ensure_canonical_workflow_stages!
  end

  let(:admin) { create(:user, role: 'admin') }
  let(:developer) { create(:user, role: 'developer') }

  def auth_headers(user)
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }
    { 'Authorization' => "Bearer #{response.parsed_body.dig('data', 'access_token')}" }
  end

  def export(path, user, params = {})
    get "/api/v1/admin/#{path}/export", params:, headers: auth_headers(user)
  end

  def exported_rows
    CSV.parse(response.body.dup.force_encoding(Encoding::UTF_8).delete_prefix("\uFEFF"))
  end

  def exported_records
    header, *rows = exported_rows
    rows.map { |row| header.zip(row).to_h }
  end

  def export_audit(action_code)
    AuditEvent.where(action_code:).sole
  end

  def expect_csv_download(name) # rubocop:disable Metrics/AbcSize -- one check of the whole download response
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq('text/csv')
    expect(response.headers['Content-Disposition']).to include("#{name}-#{Time.zone.today.iso8601}.csv")
    expect(response.headers['Cache-Control']).to include('no-store')
    expect(response.body.bytes.first(3)).to eq([0xEF, 0xBB, 0xBF])
  end

  def local_form(number) = number.sub(Admin::Exports::ListCsv::PAKISTANI_MOBILE_FORMAT, '0\1-\2')

  describe 'mobilizations' do
    def flight_for(name, **attributes)
      assignment = create(:candidate_assignment, candidate: create(:candidate, full_name: name))
      create(:candidate_flight_detail, candidate_assignment: assignment, **attributes)
    end

    it 'downloads every match in the list order, with Pakistan times, and audits the filter names' do
      travel_to Time.utc(2026, 11, 21, 6, 0)
      detail = flight_for('Booked Candidate', flight_departure_at: Time.utc(2026, 12, 1, 9, 30),
                                              boarding_pass_uploaded_at: Time.utc(2026, 11, 21, 5, 0))
      flight_for('Booked Later', flight_departure_at: Time.utc(2026, 12, 5, 9, 30))
      flight_for('Other Person', flight_departure_at: Time.utc(2026, 12, 2, 9, 30))

      export('mobilizations', admin, { search: 'Booked', sort: 'departure_at', page: { size: 1 } })

      expect_csv_download('mobilizations')
      expect(exported_records.pluck('Name')).to eq(['Booked Candidate', 'Booked Later'])
      expect(exported_records.first).to include(
        'File number' => detail.candidate_assignment.registration_number.to_s, 'Airline' => 'Qatar Airways',
        'Departure' => '01-12-2026 14:30', 'Ticket' => 'Not attached', 'Boarding pass' => 'Uploaded',
        'Boarding pass uploaded' => '21-11-2026 10:00', 'Status' => 'Scheduled'
      )
      expect(export_audit('mobilizations_exported')).to have_attributes(actor: admin)
      expect(export_audit('mobilizations_exported').metadata).to eq('row_count' => 2, 'filter_codes' => ['search'])
    end

    it 'is refused to staff who cannot see the list' do
      RolePermission.joins(:role, :permission)
                    .where(roles: { code: 'finance' }, permissions: { code: %w[view_candidates manage_candidates] })
                    .destroy_all

      export('mobilizations', create(:user, role: 'finance'))

      expect(response).to have_http_status(:forbidden)
      expect(AuditEvent.where(action_code: 'mobilizations_exported')).to be_empty
    end
  end

  describe 'payments' do
    def payment_for(name, **attributes)
      candidate = create(:candidate, full_name: name, cnic: "42101-#{format('%07d', rand(10_000_000))}-1")
      create(:payment, candidate_assignment: create(:candidate_assignment, candidate:), **attributes)
    end

    it 'downloads the filtered payments with the full CNIC' do
      payment = payment_for('Zainab Bibi', status_code: 'checkout_pending', external_reference: 'EXT-1',
                                           amount: 30_060, kuickpay_fee_amount: 60)
      payment_for('Filtered Out', status_code: 'failed')

      export('payments', create(:user, role: 'finance'), { filter: { status: 'checkout_pending' } })

      expect_csv_download('payments')
      record = exported_records.sole
      expect(record).to include('Name' => 'Zainab Bibi', 'Reference' => 'EXT-1',
                                'Payment status' => 'Checkout pending', 'Payment type' => 'Onboarding fee',
                                'Reconciliation' => 'Clean', 'Fee' => '30000.0', 'KuickPay fee' => '60.0',
                                'Candidate pays' => '30060.0')
      expect(record['CNIC']).to eq(payment.candidate_assignment.candidate.cnic)
      expect(export_audit('payments_exported').metadata).to eq('row_count' => 1, 'filter_codes' => ['status'])
    end

    it 'is refused to staff without a payment permission' do
      export('payments', create(:user, role: 'hr'))

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'document reviews' do
    def submission_for(name, status_code:)
      assignment = create(:candidate_assignment, candidate: create(:candidate, full_name: name))
      document = create(:candidate_document, candidate_assignment: assignment, status_code:)
      submission = create(:candidate_document_submission, candidate_assignment: assignment,
                                                          submitted_at: Time.utc(2026, 11, 20, 9, 0))
      create(:candidate_document_submission_item, candidate_document_submission: submission,
                                                  candidate_document: document, required: true,
                                                  requirement_code: document.document_type.code)
    end

    it 'downloads the waiting queue by default, with each review count' do
      submission_for('Waiting Person', status_code: 'under_verification')

      export('document_submissions', admin)

      expect_csv_download('document-reviews')
      expect(exported_records.sole).to include(
        'Name' => 'Waiting Person', 'Submitted at' => '20-11-2026 14:00', 'Review status' => 'Pending review',
        'Verified' => '0', 'Rejected' => '0', 'Waiting for review' => '1', 'Required' => '1'
      )
      expect(export_audit('document_reviews_exported').metadata).to eq('row_count' => 1, 'filter_codes' => [])
    end

    it 'is refused to staff who cannot review documents' do
      export('document_submissions', create(:user, role: 'finance'))

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body.dig('errors', 0, 'code')).to eq('review_not_allowed')
    end
  end

  describe 'bulk calls' do
    let(:voice) { create(:robocall_voice) }

    it 'downloads the listed candidates for the call type, with the full mobile number' do
      called, assignment = candidate_at('verified', full_name: 'Already Called')
      candidate_at('verified', full_name: 'Not Yet')
      call_with_voice(assignment, voice, outcome: 'answered', status: 'completed')

      export('bulk_calls', developer, { robocall_voice_id: voice.public_id, called: 'all' })

      expect_csv_download('bulk-calls')
      records = exported_records.index_by { |record| record['Name'] }
      expect(records.keys).to contain_exactly('Already Called', 'Not Yet')
      expect(records['Already Called']).to include('Call' => 'Called', 'Last call status' => 'Completed',
                                                   'Last call result' => 'Answered')
      expect(records['Not Yet']).to include('Call' => 'Not called', 'Last called at' => nil)
      expect(records['Already Called']['Mobile number']).to eq(local_form(called.mobile_number))
      expect(export_audit('bulk_call_candidates_exported').metadata).to include('row_count' => 2)
    end

    it 'is refused to staff without the bulk call permission' do
      export('bulk_calls', create(:user, role: 'finance'), { robocall_voice_id: voice.public_id })

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'bulk SMS' do
    before { create(:sms_template, message_code: 'registered', template_id_en: '20001') }

    it 'downloads the listed candidates for the message' do
      sent, assignment = candidate_at('verified', full_name: 'Already Sent')
      candidate_at('verified', full_name: 'Not Yet')
      sms_for(assignment, 'registered', sent_at: Time.current)

      export('bulk_sms', developer, { message_code: 'registered', sent: 'all', filter: { status: 'verified' } })

      expect_csv_download('bulk-sms')
      records = exported_records.index_by { |record| record['Name'] }
      expect(records['Already Sent']).to include('SMS' => 'Sent', 'Last SMS status' => 'Sent')
      expect(records['Not Yet']).to include('SMS' => 'Not sent', 'Last SMS status' => nil)
      expect(records['Already Sent']['Mobile number']).to eq(local_form(sent.mobile_number))
      expect(export_audit('bulk_sms_candidates_exported').metadata['filter_codes']).to include('status', 'sent')
    end

    it 'refuses a message that cannot be sent in bulk' do
      export('bulk_sms', developer, { message_code: 'otp' })

      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'is refused to staff without send_bulk_sms' do
      export('bulk_sms', admin, { message_code: 'registered' })

      expect(response).to have_http_status(:forbidden)
    end
  end

  it 'neutralizes a name a spreadsheet would run as a formula' do
    assignment = create(:candidate_assignment, candidate: create(:candidate, full_name: '=SUM(A1)'))
    create(:candidate_flight_detail, candidate_assignment: assignment)

    export('mobilizations', admin)

    expect(exported_records.sole['Name']).to eq("'=SUM(A1)")
  end
end
