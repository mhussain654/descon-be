# frozen_string_literal: true

require 'rails_helper'
require 'csv'

RSpec.describe 'API V1 Admin Candidate Export', type: :request do
  before do
    ensure_staff_authorization_reference_data!
    ensure_canonical_workflow_stages!
  end

  let(:actor) { create(:user, role: 'hr') }
  let(:headers) { auth_headers(actor) }

  def auth_headers(user)
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }
    { 'Authorization' => "Bearer #{response.parsed_body.dig('data', 'access_token')}" }
  end

  def candidate_with(attributes, assignment = {})
    candidate = create(:candidate, **attributes)
    create(:candidate_assignment, candidate:, **assignment)
    candidate
  end

  def export(params = {}, request_headers: headers)
    get '/api/v1/admin/candidates/export', params:, headers: request_headers
  end

  def exported_rows
    CSV.parse(response.body.dup.force_encoding(Encoding::UTF_8).delete_prefix("\uFEFF"))
  end

  def exported_names
    exported_rows.drop(1).map(&:first)
  end

  it 'downloads the six columns for each candidate' do
    candidate = candidate_with(
      { full_name: 'Ayesha Khan', cnic: '42101-1234567-1', passport_number: 'AB123456',
        mobile_number: '+923001234567' },
      { registration_number: 900_001 }
    )

    export

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq('text/csv')
    expect(response.headers['Content-Disposition']).to include("candidates-#{Time.zone.today.iso8601}.csv")
    expect(response.headers['Cache-Control']).to include('no-store')
    expect(response.body.bytes.first(3)).to eq([0xEF, 0xBB, 0xBF])
    expect(exported_rows).to eq(
      [
        ['Name', 'CNIC', 'Mobile number', 'File number', 'Passport', 'Current stage'],
        ['Ayesha Khan', '42101-1234567-1', '0300-1234567', '900001', 'AB123456',
         candidate.current_assignment.current_workflow_stage.name_for]
      ]
    )
  end

  it 'applies the list search, filters and sort, and ignores pagination' do
    country = create(:country, code: 'export_country')
    %w[Bilal Ahmed Careem].each_with_index do |name, index|
      candidate_with({ full_name: "#{name} Match" }, { country:, registration_number: 910_001 + index })
    end
    candidate_with({ full_name: 'Elsewhere Match' }, { registration_number: 910_010 })
    candidate_with({ full_name: 'Not searched' }, { country:, registration_number: 910_011 })

    export({ search: 'Match', filter: { country_code: 'export_country' }, sort: 'full_name',
             page: { size: 1, number: 2 } })

    expect(exported_names).to eq(['Ahmed Match', 'Bilal Match', 'Careem Match'])
  end

  it 'writes a candidate with several assignments once, with the current one' do
    candidate = candidate_with({ full_name: 'Returning Worker' },
                               { registration_number: 800_001, created_at: 2.years.ago })
    create(:candidate_assignment, candidate:, registration_number: 800_002)

    export

    expect(exported_rows.drop(1).map { |row| row.values_at(0, 3) }).to eq([['Returning Worker', '800002']])
  end

  it 'keeps the sorted order across batches' do
    stub_const('Admin::Candidates::CsvExport::BATCH_SIZE', 2)
    [3, 1, 2].each { |number| candidate_with({ full_name: "Number #{number}" }, { registration_number: number }) }

    export({ sort: 'registration_number' })

    expect(exported_names).to eq(['Number 1', 'Number 2', 'Number 3'])
  end

  it 'leaves test campaign candidates out when all campaigns are selected' do
    candidate_with({ full_name: 'Real Person' })
    candidate_with({ full_name: 'Test Person' }, { campaign: create(:campaign, :test) })

    export

    expect(exported_names).to eq(['Real Person'])
  end

  it 'writes Urdu headers for an Urdu request' do
    export(request_headers: headers.merge('X-Locale' => 'ur'))

    expect(exported_rows.first.first).to eq('نام')
  end

  it 'neutralizes a name that a spreadsheet would run as a formula' do
    candidate_with({ full_name: '=HYPERLINK("x")' })

    export

    expect(exported_names).to eq([%('=HYPERLINK("x"))])
  end

  it 'leaves file number, passport and stage empty when there are none' do
    create(:candidate, full_name: 'No Assignment', passport_number: nil)

    export

    expect(exported_rows.last.values_at(3, 4, 5)).to eq([nil, nil, nil])
  end

  it 'records who exported, how many and which filters, without their values' do
    candidate_with({ full_name: 'Audited', cnic: '42101-9999999-1' })

    export({ search: '42101-9999999-1', filter: { sms_sender: Candidate.last.sms_sender } })

    event = AuditEvent.find_by!(action_code: 'candidates_exported')
    expect(event).to have_attributes(actor_id: actor.id, entity_type: 'User', entity_id: actor.id)
    expect(event.metadata).to eq('candidate_count' => 1, 'filter_codes' => %w[sms_sender search])
  end

  it 'rejects an invalid filter without auditing an export' do
    export({ filter: { nonsense: '1' } })

    expect(response).to have_http_status(:bad_request)
    expect(AuditEvent.where(action_code: 'candidates_exported')).to be_empty
  end

  it 'requires a candidate-view permission' do
    role_permissions = RolePermission.joins(:role, :permission)
                                     .where(roles: { code: 'hr' },
                                            permissions: { code: %w[view_candidates manage_candidates] })
    role_permissions.destroy_all

    export

    expect(response).to have_http_status(:forbidden)
  end

  it 'rejects an unauthenticated request' do
    export(request_headers: {})

    expect(response).to have_http_status(:unauthorized)
  end
end
