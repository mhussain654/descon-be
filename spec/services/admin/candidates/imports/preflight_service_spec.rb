# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::Candidates::Imports::PreflightService do
  before { ensure_candidate_import_reference_data! }

  let(:actor) { create(:user, role: 'hr') }

  def upload(rows)
    content = CSV.generate do |csv|
      csv << Admin::Candidates::Imports::CsvFileParser::SUPPORTED_HEADERS
      rows.each { |row| csv << row }
    end
    tempfile = Tempfile.new(['candidate-import', '.csv'])
    tempfile.write(content)
    tempfile.rewind
    Rack::Test::UploadedFile.new(tempfile.path, 'text/csv', original_filename: 'candidate-import-template-v1.csv')
  end

  def valid_row(**overrides)
    values = {
      'full_name' => 'Imported Candidate', 'cnic' => '42101-1234567-1', 'mobile_number' => '+923001234567',
      'registration_number' => '001001', 'preferred_locale' => 'en', 'candidate_status' => 'registered',
      'workflow_stage_code' => 'registered', 'country_code' => 'qatar', 'project_code' => 'qatar_infrastructure',
      'craft_code' => 'electrician', 'active' => 'true', 'passport_number' => 'AB123456',
      'next_of_kin_name' => '', 'next_of_kin_relationship' => '', 'next_of_kin_mobile_number' => '',
      'next_of_kin_cnic' => '', 'email' => '', 'template_version' => 'v1'
    }.merge(overrides.stringify_keys)
    Admin::Candidates::Imports::CsvFileParser::SUPPORTED_HEADERS.map { |header| values.fetch(header) }
  end

  it 'commits only the persisted accepted snapshot' do
    preflight = described_class.call(actor:, file: upload([valid_row]),
                                     request_id: 'preflight-1')

    expect(preflight).to include(accepted_rows: 1, rejected_rows: 0)

    result = Admin::Candidates::Imports::CommitService.call(
      actor:, token: preflight.fetch(:preflight_token), request_id: 'commit-1'
    )

    expect(result).to include(status: 'queued', accepted_rows: 1)
    Admin::Candidates::Imports::BatchExecutionService.call(import_id: result.fetch(:import_id), request_id: 'execute-1')
    candidate = Candidate.find_by!(cnic: '42101-1234567-1')
    expect(candidate.candidate_assignments.find_by!(registration_number: '001001')).to be_present
  end

  it 'imports the optional email column, trimmed and lowercased' do
    preflight = described_class.call(actor:, file: upload([valid_row('email' => ' Imported@Example.COM ')]),
                                     request_id: 'preflight-email')
    result = Admin::Candidates::Imports::CommitService.call(
      actor:, token: preflight.fetch(:preflight_token), request_id: 'commit-email'
    )
    Admin::Candidates::Imports::BatchExecutionService.call(import_id: result.fetch(:import_id), request_id: 'run-email')

    expect(Candidate.find_by!(cnic: '42101-1234567-1').email).to eq('imported@example.com')
  end

  it 'rejects a row with a malformed email, showing the value' do
    result = described_class.call(actor:, file: upload([valid_row('email' => 'not-an-email')]),
                                  request_id: 'preflight-bad-email')

    expect(result).to include(accepted_rows: 0, rejected_rows: 1)
    expect(result.fetch(:errors)).to include(hash_including(field: 'email', code: 'invalid_email',
                                                            value: 'not-an-email'))
  end

  it 'imports a mobile number with a spreadsheet zero after 92 as the right number' do
    preflight = described_class.call(actor:, file: upload([valid_row('mobile_number' => '9203008809282')]),
                                     request_id: 'preflight-trunk-zero')
    result = Admin::Candidates::Imports::CommitService.call(
      actor:, token: preflight.fetch(:preflight_token), request_id: 'commit-trunk-zero'
    )
    Admin::Candidates::Imports::BatchExecutionService.call(import_id: result.fetch(:import_id),
                                                           request_id: 'run-trunk-zero')

    expect(Candidate.find_by!(cnic: '42101-1234567-1').mobile_number).to eq('+923008809282')
  end

  it 'rejects a mobile number a digit short or too long instead of saving it wrong' do
    rows = [valid_row('mobile_number' => '92324496066'),
            valid_row('cnic' => '42101-1234567-2', 'mobile_number' => '92300123456789', 'registration_number' => '',
                      'passport_number' => '')]
    result = described_class.call(actor:, file: upload(rows), request_id: 'preflight-bad-mobile')

    expect(result).to include(accepted_rows: 0, rejected_rows: 2)
    expect(result.fetch(:errors).pluck(:code).uniq).to eq(['invalid_mobile_number'])
  end

  it 'rejects a row whose mobile belongs to an existing candidate, written without the plus' do
    create(:candidate, mobile_number: '+923001234567')

    result = described_class.call(actor:, file: upload([valid_row('mobile_number' => '923001234567')]),
                                  request_id: 'preflight-existing-mobile')

    expect(result).to include(accepted_rows: 0, rejected_rows: 1)
    expect(result.fetch(:errors)).to include(hash_including(field: 'mobile_number', code: 'duplicate_mobile_number'))
  end

  it "matches the client's own names for a country, project and craft through their import aliases" do
    Country.find_by!(code: 'qatar').update!(import_aliases: ['qtr'])
    Project.find_by!(code: 'qatar_infrastructure').update!(import_aliases: ['9622'])
    Craft.find_by!(code: 'electrician').update!(import_aliases: ['industrial electrician'])

    result = described_class.call(
      actor:, request_id: 'preflight-aliases',
      file: upload([valid_row('country_code' => 'QTR', 'project_code' => ' 9622 ',
                              'craft_code' => 'INDUSTRIAL ELECTRICIAN')])
    )

    expect(result).to include(accepted_rows: 1, rejected_rows: 0)
  end

  it 'returns field-addressable errors for partial next-of-kin data without scheduling the row' do
    result = described_class.call(
      actor:, file: upload([valid_row('next_of_kin_name' => 'Relative')]), request_id: 'preflight-kin'
    )

    expect(result).to include(accepted_rows: 0, rejected_rows: 1)
    expect(result.fetch(:errors)).to include(hash_including(field: 'next_of_kin_relationship',
                                                            code: 'incomplete_next_of_kin'))
  end

  it "shows each rejected row's offending cell, masking identity numbers" do
    Candidate.find_by(cnic: '42101-1234567-1') || create(:candidate, cnic: '42101-1234567-1')
    rows = [
      valid_row('cnic' => '42109-1234567-9', 'mobile_number' => '+923001234569', 'registration_number' => '001009',
                'craft_code' => 'Crane Opereator'),
      valid_row('mobile_number' => '+923001234568', 'registration_number' => '001008', 'passport_number' => '')
    ]

    result = described_class.call(actor:, file: upload(rows), request_id: 'preflight-values')

    expect(result.fetch(:errors)).to contain_exactly(
      hash_including(row: 2, field: 'craft_code', code: 'unknown_craft_code', value: 'Crane Opereator'),
      hash_including(row: 3, field: 'cnic', code: 'duplicate_candidate', value: '42101-*******-1')
    )
    batch = CandidateImportBatch.find_by!(public_id: result.fetch(:import_id))
    expect(batch.row_results.where(status: 'rejected').order(:row_number).pluck(:error_value))
      .to eq(['Crane Opereator', '42101-*******-1'])
  end

  it 'returns the completed result for an identical commit replay without duplicating candidates' do
    preflight = described_class.call(actor:, file: upload([valid_row]),
                                     request_id: 'preflight-replay')
    first = Admin::Candidates::Imports::CommitService.call(actor:, token: preflight.fetch(:preflight_token),
                                                           request_id: 'commit-replay')
    Admin::Candidates::Imports::BatchExecutionService.call(import_id: first.fetch(:import_id),
                                                           request_id: 'execute-replay')
    second = Admin::Candidates::Imports::CommitService.call(actor:, token: preflight.fetch(:preflight_token),
                                                            request_id: 'commit-replay')

    expect(second).to include(status: 'completed', committed_rows: 1)
    expect(Candidate.where(cnic: '42101-1234567-1').count).to eq(1)
  end
end
