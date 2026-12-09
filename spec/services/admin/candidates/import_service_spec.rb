# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::Candidates::ImportService do
  let(:actor) { create(:user, role: 'executive') }

  before do
    ensure_candidate_import_reference_data!
  end

  def uploaded_csv(content, filename: 'candidates.csv', content_type: 'text/csv')
    tempfile = Tempfile.new([File.basename(filename, '.csv'), '.csv'])
    tempfile.write(content)
    tempfile.rewind
    Rack::Test::UploadedFile.new(tempfile.path, content_type, original_filename: filename)
  end

  def csv_content(*rows)
    CSV.generate do |csv|
      csv << %w[
        full_name
        cnic
        mobile_number
        registration_number
        preferred_locale
        candidate_status
        workflow_stage_code
        country_code
        project_code
        craft_code
        active
      ]
      rows.each { |row| csv << row }
    end
  end

  describe '.call' do
    it 'imports valid rows and creates candidate assignments in one pass' do
      result = described_class.call(
        actor:,
        file: uploaded_csv(
          csv_content(
            ['Candidate One', '42101-1234567-1', '+923001234567', '001001', 'en', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true'],
            ['Candidate Two', '42102-1234567-2', '+923001234568', '001002', 'ur', 'registered', 'documents_pending', 'uae',
             'qatar_energy', 'welder', 'inactive']
          )
        ),
        request_id: 'req-import-1'
      )

      expect(result).to include(successful_rows: 2, failed_rows: 0, skipped_rows: 0, total_rows: 2)
      expect(Candidate.count).to eq(2)
      expect(CandidateAssignment.count).to eq(2)
      expect(Candidate.find_by!(cnic: '42102-1234567-2')).not_to be_active
    end

    it 'rejects invalid file types' do
      expect do
        described_class.call(
          actor:,
          file: uploaded_csv('not,csv', filename: 'candidates.txt', content_type: 'text/plain'),
          request_id: 'req-import-2'
        )
      end.to raise_error(ValidationError) { |error| expect(error.field).to eq('candidate_import.file') }
    end

    it 'rejects oversized files' do
      stub_const("#{Admin::Candidates::Imports::CsvFileParser}::MAX_FILE_BYTES", 10)

      expect do
        described_class.call(
          actor:,
          file: uploaded_csv(csv_content(['Candidate', '42101-1234567-1', '+923001234567', '001001', 'en', 'registered',
                                          'registered', 'qatar', 'qatar_infrastructure', 'electrician', 'true'])),
          request_id: 'req-import-3'
        )
      end.to raise_error(ValidationError)
    end

    it 'rejects missing required headers before processing rows, but not a missing language column' do
      file = uploaded_csv("full_name,cnic\nCandidate,42101-1234567-1\n")
      message = nil

      expect { described_class.call(actor:, file:, request_id: 'req-import-4') }
        .to raise_error(ValidationError) { |error| message = error.message }
      expect(message).to include('candidate_status')
      expect(message).not_to include('preferred_locale')
    end

    it 'rejects malformed csv payloads' do
      file = uploaded_csv(%(full_name,cnic\n"broken,42101-1234567-1))

      expect do
        described_class.call(actor:, file:, request_id: 'req-import-invalid-csv')
      end.to raise_error(ValidationError) { |error| expect(error.field).to eq('candidate_import.file') }
    end

    it 'rejects csv files with no candidate rows' do
      expect do
        described_class.call(actor:, file: uploaded_csv(csv_content), request_id: 'req-import-empty')
      end.to raise_error(ValidationError) { |error| expect(error.message).to include('does not contain') }
    end

    it 'rejects csv files that exceed the configured maximum row count' do
      stub_const("#{Admin::Candidates::Imports::CsvFileParser}::MAX_ROWS", 1)

      expect do
        described_class.call(
          actor:,
          file: uploaded_csv(
            csv_content(
              ['Candidate One', '42101-1234567-1', '+923001234567', '001001', 'en', 'registered', 'registered', 'qatar',
               'qatar_infrastructure', 'electrician', 'true'],
              ['Candidate Two', '42102-1234567-2', '+923001234568', '001002', 'ur', 'registered', 'documents_pending', 'uae',
               'qatar_energy', 'welder', 'false']
            )
          ),
          request_id: 'req-import-too-many-rows'
        )
      end.to raise_error(ValidationError) { |error| expect(error.field).to eq('candidate_import.file') }
    end

    it 'reports invalid rows, duplicate rows within the CSV, and existing database duplicates safely' do
      create(:candidate, cnic: '42103-1234567-3')
      create(:candidate_assignment, registration_number: '009999')

      result = described_class.call(
        actor:,
        file: uploaded_csv(
          csv_content(
            ['Invalid Candidate', 'bad-cnic', 'abc', '001003', 'en', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true'],
            ['Duplicate In File A', '42104-1234567-4', '+923001234569', '001004', 'en', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true'],
            ['Duplicate In File B', '42104-1234567-4', '+923001234570', '001005', 'en', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true'],
            ['Existing Candidate', '42103-1234567-3', '+923001234571', '001006', 'en', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true'],
            ['Existing Reference', '42105-1234567-5', '+923001234572', '009999', 'en', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true']
          )
        ),
        request_id: 'req-import-5'
      )

      expect(result[:successful_rows]).to eq(1)
      expect(result[:failed_rows]).to eq(2)
      expect(result[:skipped_rows]).to eq(2)
      expect(result[:errors]).to include(
        include(row: 2, field: 'cnic', code: 'invalid_cnic', value: 'ba****ic'),
        include(row: 4, field: 'cnic', code: 'duplicate_cnic_in_file', value: '42104-*******-4'),
        include(row: 5, field: 'cnic', code: 'duplicate_candidate', value: '42103-*******-3'),
        include(row: 6, field: 'registration_number', code: 'duplicate_registration_number', value: '009999')
      )
      expect(result[:errors].pluck(:value).join).not_to include('1234567')
    end

    it 'imports a client-style file: blank language, "Not Registered" labels, and craft job titles' do
      result = described_class.call(
        actor:,
        file: uploaded_csv(
          csv_content(
            ['Client Blank', '42131-1234567-1', '923001234567', '001030', '', '', '', 'qatar',
             'qatar_infrastructure', 'Electrician', 'TRUE'],
            ['Client Misspelt', '42132-1234567-2', '923001234568', '001031', ' ', 'Not Registred', 'Not Registred', 'qatar',
             'qatar_infrastructure', '  welder ', 'TRUE'],
            ['Client Code', '42133-1234567-3', '923001234569', '001032', 'UR', 'NOT_REGISTERED', 'not registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'TRUE']
          )
        ),
        request_id: 'req-import-client-file'
      )

      expect(result).to include(successful_rows: 3, failed_rows: 0)
      candidates = Candidate.where(cnic: %w[42131-1234567-1 42132-1234567-2 42133-1234567-3]).index_by(&:cnic)
      expect(candidates.transform_values(&:preferred_locale))
        .to eq('42131-1234567-1' => nil, '42132-1234567-2' => nil, '42133-1234567-3' => 'ur')
      # Imported as registered, which auto-advances straight to documents_pending.
      expect(candidates.values.map(&:status_code)).to all(eq('documents_pending'))
      assignments = CandidateAssignment.where(candidate: candidates.values).includes(:craft, :current_workflow_stage)
      expect(assignments.map { |assignment| assignment.current_workflow_stage.code }).to all(eq('documents_pending'))
      expect(assignments.map { |assignment| assignment.craft.code }).to contain_exactly('electrician', 'welder', 'electrician')
    end

    it 'imports a file without a language column, matching country and project by English name' do
      content = CSV.generate do |csv|
        csv << %w[full_name cnic mobile_number registration_number candidate_status workflow_stage_code country_code
                  project_code craft_code active email]
        csv << ['Named Lookups', '42135-1234567-5', '923001234571', '001034', 'Not Registred', 'Not Registred',
                'Qatar', ' qatar   INFRASTRUCTURE ', 'Welder', 'TRUE', '']
      end

      result = described_class.call(actor:, file: uploaded_csv(content), request_id: 'req-import-named')

      expect(result).to include(successful_rows: 1, failed_rows: 0)
      candidate = Candidate.find_by!(cnic: '42135-1234567-5')
      expect(candidate.preferred_locale).to be_nil
      assignment = candidate.candidate_assignments.sole
      expect([assignment.country.code, assignment.project.code, assignment.craft.code])
        .to eq(%w[qatar qatar_infrastructure welder])
    end

    it 'rejects a registration number that is not a whole number, and allows a blank one' do
      content = CSV.generate do |csv|
        csv << %w[full_name cnic mobile_number registration_number candidate_status workflow_stage_code country_code
                  project_code craft_code active]
        csv << ['Bad File', '42137-1234567-7', '923001234573', 'DES-1', '', '', 'qatar', 'qatar_infrastructure',
                'electrician', 'TRUE']
        csv << ['No File', '42138-1234567-8', '923001234574', '', '', '', 'qatar', 'qatar_infrastructure',
                'electrician', 'TRUE']
      end

      result = described_class.call(actor:, file: uploaded_csv(content), request_id: 'req-import-file-number')

      expect(result).to include(successful_rows: 1, failed_rows: 1)
      expect(result[:errors]).to contain_exactly(include(row: 2, field: 'registration_number', code: 'invalid_registration_number'))
      expect(Candidate.find_by!(cnic: '42138-1234567-8').current_assignment.registration_number).to be_nil
    end

    it "reads the registration number from a column named as in the client's files or KuickPay's CSV" do
      %w[file_number reference_number registrationNumber].each_with_index do |header, index|
        content = CSV.generate do |csv|
          csv << ['full_name', 'cnic', 'mobile_number', header, 'candidate_status', 'workflow_stage_code',
                  'country_code', 'project_code', 'craft_code', 'active']
          csv << ["Alias #{index}", "4214#{index}-1234567-1", "92300123460#{index}", "60000#{index}", '', '', 'qatar',
                  'qatar_infrastructure', 'electrician', 'TRUE']
        end

        result = described_class.call(actor:, file: uploaded_csv(content), request_id: "req-alias-#{index}")

        expect(result).to include(successful_rows: 1)
        expect(Candidate.find_by!(cnic: "4214#{index}-1234567-1").current_assignment.registration_number)
          .to eq(600_000 + index)
      end
    end

    it 'rejects a project that matches neither a code nor an English project name' do
      result = described_class.call(
        actor:,
        file: uploaded_csv(
          csv_content(['Typo Project', '42136-1234567-6', '923001234572', '001035', '', '', '', 'Qatar',
                       'Qatar Infrastracture', 'electrician', 'TRUE'])
        ),
        request_id: 'req-import-project-typo'
      )

      expect(result[:errors]).to contain_exactly(
        include(row: 2, field: 'project_code', code: 'unknown_project_code', value: 'Qatar Infrastracture')
      )
    end

    it 'rejects a craft that matches neither a code nor an English craft name' do
      result = described_class.call(
        actor:,
        file: uploaded_csv(
          csv_content(['Typo Craft', '42134-1234567-4', '923001234570', '001033', '', '', '', 'qatar',
                       'qatar_infrastructure', 'Electricain', 'TRUE'])
        ),
        request_id: 'req-import-craft-typo'
      )

      expect(result).to include(successful_rows: 0, failed_rows: 1)
      expect(result[:errors]).to contain_exactly(
        include(row: 2, field: 'craft_code', code: 'unknown_craft_code', value: 'Electricain')
      )
    end

    it 'reports field-level row errors for invalid locale, status, active state, unknown catalogs, and duplicate references in the same file' do
      result = described_class.call(
        actor:,
        file: uploaded_csv(
          csv_content(
            ['Bad Metadata', '42111-1234567-1', '+923001234567', '001010', 'fr', 'Needs Review', 'missing_stage', 'missing_country',
             'missing_project', 'missing_craft', 'maybe'],
            ['Duplicate Ref A', '42112-1234567-2', '+923001234568', '001011', 'en', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true'],
            ['Duplicate Ref B', '42113-1234567-3', '+923001234569', '001011', 'en', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true']
          )
        ),
        request_id: 'req-import-field-errors'
      )

      expect(result[:successful_rows]).to eq(1)
      expect(result[:failed_rows]).to eq(2)
      expect(result[:errors]).to include(
        include(row: 2, field: 'preferred_locale', code: 'invalid_preferred_locale'),
        include(row: 2, field: 'candidate_status', code: 'invalid_candidate_status'),
        include(row: 2, field: 'active', code: 'invalid_active_state'),
        include(row: 2, field: 'workflow_stage_code', code: 'unknown_workflow_stage_code'),
        include(row: 2, field: 'country_code', code: 'unknown_country_code'),
        include(row: 2, field: 'project_code', code: 'unknown_project_code'),
        include(row: 2, field: 'craft_code', code: 'unknown_craft_code'),
        include(row: 4, field: 'registration_number', code: 'duplicate_registration_number_in_file')
      )
    end

    it 'allows a later valid row when an earlier row with the same cnic fails validation' do
      result = described_class.call(
        actor:,
        file: uploaded_csv(
          csv_content(
            ['Broken Candidate', '42121-1234567-1', '+923001234567', '001020', 'fr', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true'],
            ['Corrected Candidate', '42121-1234567-1', '+923001234568', '001021', 'en', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true']
          )
        ),
        request_id: 'req-import-invalid-first'
      )

      expect(result).to include(successful_rows: 1, failed_rows: 1, skipped_rows: 0, total_rows: 2)
      expect(result[:errors]).to include(include(row: 2, field: 'preferred_locale', code: 'invalid_preferred_locale'))
      expect(Candidate.find_by!(cnic: '42121-1234567-1').full_name).to eq('Corrected Candidate')
    end

    it 'rejects a later duplicate row after the first valid row reserves the cnic within the same file' do
      result = described_class.call(
        actor:,
        file: uploaded_csv(
          csv_content(
            ['Original Candidate', '42122-1234567-2', '+923001234567', '001022', 'en', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true'],
            ['Duplicate Candidate', '42122-1234567-2', '+923001234568', '001023', 'en', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true']
          )
        ),
        request_id: 'req-import-valid-first'
      )

      expect(result).to include(successful_rows: 1, failed_rows: 1, skipped_rows: 0, total_rows: 2)
      expect(result[:errors]).to include(include(row: 3, field: 'cnic', code: 'duplicate_cnic_in_file'))
    end

    it 'records a PII-safe audit event with only summary counts' do
      described_class.call(
        actor:,
        file: uploaded_csv(
          csv_content(
            ['Candidate One', '42101-1234567-1', '+923001234567', '001001', 'en', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true']
          )
        ),
        request_id: 'req-import-6'
      )

      event = AuditEvent.find_by!(action_code: 'candidate_import_completed', entity_type: 'User', entity_id: actor.id)

      expect(event.metadata).to eq(
        'successful_rows' => 1,
        'failed_rows' => 0,
        'skipped_rows' => 0,
        'total_rows' => 1
      )
      expect(event.metadata.to_s).not_to include('42101-1234567-1')
      expect(event.metadata.to_s).not_to include('+923001234567')
    end

    it 'rolls back imported candidates when the audit event cannot be persisted' do
      allow(AuditEvent).to receive(:create!).and_raise(ActiveRecord::RecordInvalid.new(AuditEvent.new))

      expect do
        described_class.call(
          actor:,
          file: uploaded_csv(
            csv_content(
              ['Candidate One', '42131-1234567-1', '+923001234567', '001031', 'en', 'registered', 'registered', 'qatar',
               'qatar_infrastructure', 'electrician', 'true']
            )
          ),
          request_id: 'req-import-audit-failure'
        )
      end.to raise_error(ActiveRecord::RecordInvalid)

      expect(Candidate.find_by(cnic: '42131-1234567-1')).to be_nil
      expect(CandidateAssignment.find_by(registration_number: '001031')).to be_nil
    end

    it 'rolls back a candidate when assignment persistence fails and still imports later valid rows' do
      allow(Candidate).to receive(:create!).and_wrap_original do |original, *args|
        candidate = original.call(*args)
        association_proxy = candidate.candidate_assignments

        allow(association_proxy).to receive(:create!).and_wrap_original do |create_original, *create_args|
          attributes = create_args.first
          raise ActiveRecord::RecordInvalid, CandidateAssignment.new if attributes[:registration_number] == 1041

          create_original.call(*create_args)
        end

        candidate
      end

      result = described_class.call(
        actor:,
        file: uploaded_csv(
          csv_content(
            ['Broken Assignment', '42141-1234567-1', '+923001234567', '001041', 'en', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true'],
            ['Imported Candidate', '42142-1234567-2', '+923001234568', '001042', 'en', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true']
          )
        ),
        request_id: 'req-import-assignment-rollback'
      )

      expect(result).to include(successful_rows: 1, failed_rows: 1, skipped_rows: 0, total_rows: 2)
      expect(result[:errors]).to include(include(row: 2, field: 'row', code: 'validation_failed'))
      expect(Candidate.find_by(cnic: '42141-1234567-1')).to be_nil
      expect(CandidateAssignment.find_by(registration_number: '001041')).to be_nil
      expect(Candidate.find_by!(cnic: '42142-1234567-2')).to be_present
      expect(
        AuditEvent.find_by!(action_code: 'candidate_import_completed', request_id: 'req-import-assignment-rollback').metadata
      ).to eq(
        'successful_rows' => 1,
        'failed_rows' => 1,
        'skipped_rows' => 0,
        'total_rows' => 2
      )
    end

    it 'rolls back only the raced row on a unique-constraint conflict and still commits later rows and the audit event' do
      call_count = 0

      allow(Candidate).to receive(:create!).and_wrap_original do |original, *args|
        call_count += 1
        raise ActiveRecord::RecordNotUnique, 'duplicate key value violates unique constraint' if call_count == 1

        original.call(*args)
      end

      result = described_class.call(
        actor:,
        file: uploaded_csv(
          csv_content(
            ['Raced Candidate', '42151-1234567-1', '+923001234567', '001051', 'en', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true'],
            ['Imported Candidate', '42152-1234567-2', '+923001234568', '001052', 'en', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true']
          )
        ),
        request_id: 'req-import-unique-race'
      )

      expect(result).to include(successful_rows: 1, failed_rows: 0, skipped_rows: 1, total_rows: 2)
      expect(result[:errors]).to include(include(row: 2, field: 'row', code: 'duplicate_row'))
      expect(Candidate.find_by(cnic: '42151-1234567-1')).to be_nil
      expect(CandidateAssignment.find_by(registration_number: '001051')).to be_nil
      expect(Candidate.find_by!(cnic: '42152-1234567-2')).to be_present
      expect(
        AuditEvent.find_by!(action_code: 'candidate_import_completed', request_id: 'req-import-unique-race').metadata
      ).to eq(
        'successful_rows' => 1,
        'failed_rows' => 0,
        'skipped_rows' => 1,
        'total_rows' => 2
      )
    end

    it 'fails only the row whose workflow transition errors, without rolling back an earlier already-committed row' do
      call_count = 0

      allow(CandidateWorkflows::AutomaticTransitionService).to receive(:call).and_wrap_original do |original, **kwargs|
        call_count += 1
        raise WorkflowTransitionPrerequisiteError if call_count == 2

        original.call(**kwargs)
      end

      result = described_class.call(
        actor:,
        file: uploaded_csv(
          csv_content(
            ['Committed First', '42161-1234567-1', '+923001234567', '001061', 'en', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true'],
            ['Fails Transition', '42162-1234567-2', '+923001234568', '001062', 'en', 'registered', 'registered', 'qatar',
             'qatar_infrastructure', 'electrician', 'true']
          )
        ),
        request_id: 'req-import-workflow-error'
      )

      expect(result).to include(successful_rows: 1, failed_rows: 1, skipped_rows: 0, total_rows: 2)
      expect(result[:errors]).to include(include(row: 3, field: 'workflow_stage_code', code: 'workflow_transition_failed'))
      expect(Candidate.find_by(cnic: '42161-1234567-1')).to be_present
      expect(CandidateAssignment.find_by(registration_number: '001061')).to be_present
      expect(Candidate.find_by(cnic: '42162-1234567-2')).to be_nil
      expect(
        AuditEvent.find_by!(action_code: 'candidate_import_completed', request_id: 'req-import-workflow-error').metadata
      ).to eq(
        'successful_rows' => 1,
        'failed_rows' => 1,
        'skipped_rows' => 0,
        'total_rows' => 2
      )
    end
  end
end
