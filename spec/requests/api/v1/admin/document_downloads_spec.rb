# frozen_string_literal: true

require 'rails_helper'
require 'zip'

RSpec.describe 'API V1 Admin document downloads', type: :request do
  include ActiveJob::TestHelper

  before { ensure_staff_authorization_reference_data! }

  let(:developer) { create(:user, role: 'developer') }
  # Staff without the bulk downloads module: an Executive, by default.
  let(:admin) { create(:user, role: 'executive') }
  let(:verified_assignment) { assignment_for('Ahmed Khan') }
  let(:pending_assignment) { assignment_for('Bilal Raza', registration_number: nil) }
  let!(:empty_assignment) { assignment_for('Zain Ali') } # nothing submitted

  def headers(user, extra = {})
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }
    { 'Authorization' => "Bearer #{response.parsed_body.dig('data', 'access_token')}",
      'Content-Type' => 'application/json' }.merge(extra)
  end

  def data = response.parsed_body['data']

  def error_message = response.parsed_body.dig('errors', 0, 'message')

  def assignment_for(name, **attributes)
    create(:candidate_assignment, candidate: create(:candidate, full_name: name), **attributes)
  end

  def submission_for(assignment)
    CandidateDocumentSubmission.find_by(candidate_assignment: assignment) ||
      create(:candidate_document_submission, candidate_assignment: assignment)
  end

  def review(status)
    reviewed = { verified_at: Time.current, verified_by: admin }
    { 'verified' => reviewed, 'rejected' => reviewed.merge(rejection_reason: 'Unreadable.') }.fetch(status, {})
  end

  # One document type per name, shared by every candidate's document of that name.
  def document_type(name) = DocumentType.find_by(name_en: name) || create(:document_type, name_en: name)

  def type_code(name) = DocumentType.find_by!(name_en: name).code

  # A submitted document of `parts` files, each `bytes` long.
  def submit(assignment, name, status, parts: [nil], bytes: 1024)
    document = build(:candidate_document, candidate_assignment: assignment, status_code: status,
                                          document_type: document_type(name), **review(status))
    document.files = parts.each_with_index.map do |side, index|
      build(:candidate_document_file, candidate_document: document, side_code: side, position: index + 1,
                                      original_filename: "scan-#{index}.pdf", byte_size: bytes)
    end
    document.save!
    create(:candidate_document_submission_item, candidate_document_submission: submission_for(assignment),
                                                candidate_document: document)
    document
  end

  def documents_on_file
    submit(verified_assignment, 'Passport', 'verified', parts: %w[page_1 page_2], bytes: 2000)
    submit(verified_assignment, 'CNIC', 'verified', bytes: 1000)
    submit(pending_assignment, 'Passport', 'under_verification', bytes: 3000)
    submit(pending_assignment, 'Police certificate', 'rejected', bytes: 500)
  end

  def candidates(query = '', user = developer)
    get "/api/v1/admin/document_downloads/candidates#{query}", headers: headers(user)
  end

  def ask_for(body, user = developer, key: SecureRandom.uuid)
    post '/api/v1/admin/document_downloads', params: { document_download: body }.to_json,
                                             headers: headers(user, 'Idempotency-Key' => key)
  end

  def folder(assignment)
    candidate = assignment.candidate
    [candidate.full_name, candidate.cnic, assignment.registration_number].compact.join('_')
  end

  def entries(zip_bytes)
    Zip::File.open_buffer(StringIO.new(zip_bytes)).entries.map(&:name).sort
  end

  def files_in(zip_bytes) = entries(zip_bytes).reject { |name| name.end_with?('/') }

  def folders_in(zip_bytes) = entries(zip_bytes).select { |name| name.end_with?('/') }

  describe 'choosing candidates' do
    before { documents_on_file }

    it 'lists candidates by name with the size of their documents', :aggregate_failures do
      candidates

      expect(response).to have_http_status(:ok)
      expect(data.pluck('full_name')).to eq(['Ahmed Khan', 'Bilal Raza', 'Zain Ali'])
      expect(data.first).to include(
        'cnic' => verified_assignment.candidate.cnic, 'registration_number' => verified_assignment.registration_number,
        'craft' => { 'code' => verified_assignment.craft.code, 'name' => verified_assignment.craft.name_en },
        'documents' => { 'all' => { 'file_count' => 3, 'byte_size' => 5000 },
                         'verified' => { 'file_count' => 3, 'byte_size' => 5000 } }
      )
      # The rejected document is never part of a download.
      expect(data.second['documents']).to eq('all' => { 'file_count' => 1, 'byte_size' => 3000 },
                                             'verified' => { 'file_count' => 0, 'byte_size' => 0 })
      # Totals count the candidates with something in each set: only they go in a ZIP by default.
      expect(response.parsed_body.dig('meta', 'totals')).to eq(
        'candidate_count' => 3, 'all' => { 'candidate_count' => 2, 'file_count' => 4, 'byte_size' => 8000 },
        'verified' => { 'candidate_count' => 1, 'file_count' => 3, 'byte_size' => 5000 }
      )
      expect(response.parsed_body.dig('meta', 'limits'))
        .to eq('max_candidates' => 200, 'max_parts' => 10, 'seconds_per_file' => 0.5,
               'bytes_per_second' => 2_097_152, 'kept_for_hours' => 48)
    end

    it 'filters by document status, search and craft', :aggregate_failures do
      names = lambda do |query|
        candidates(query)
        data.pluck('full_name')
      end

      expect(names.call('?filter[document_status]=with_documents')).to eq(['Ahmed Khan', 'Bilal Raza'])
      expect(names.call('?filter[document_status]=without_documents')).to eq(['Zain Ali'])
      expect(names.call('?filter[document_status]=verified')).to eq(['Ahmed Khan'])
      expect(names.call('?filter[document_status]=pending')).to eq(['Bilal Raza'])
      expect(names.call("?search=#{pending_assignment.candidate.cnic}")).to eq(['Bilal Raza'])
      expect(names.call("?filter[craft_code]=#{verified_assignment.craft.code}")).to eq(['Ahmed Khan'])
    end

    it 'lists every document type to choose from, by name' do
      candidates

      names = response.parsed_body.dig('meta', 'document_types').pluck('name')
      expect(names).to eq(DocumentType.order(:name_en, :code).pluck(:name_en))
    end

    it 'counts only the chosen document types in the sizes and totals', :aggregate_failures do
      candidates("?document_type_codes[]=#{type_code('CNIC')}")

      expect(data.pluck('full_name')).to eq(['Ahmed Khan', 'Bilal Raza', 'Zain Ali'])
      expect(data.first['documents']).to eq('all' => { 'file_count' => 1, 'byte_size' => 1000 },
                                            'verified' => { 'file_count' => 1, 'byte_size' => 1000 })
      expect(data.second['documents']['all']).to eq('file_count' => 0, 'byte_size' => 0)
      expect(response.parsed_body.dig('meta', 'totals', 'all'))
        .to eq('candidate_count' => 1, 'file_count' => 1, 'byte_size' => 1000)
    end

    it 'refuses an unknown document type, or one not given as a list', :aggregate_failures do
      candidates('?document_type_codes[]=no_such_type')
      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('document_type_codes')

      candidates("?document_type_codes=#{type_code('CNIC')}")
      expect(response).to have_http_status(:bad_request)
    end

    it 'refuses an unknown filter or status, or a bad page number', :aggregate_failures do
      candidates('?filter[project_code]=x')
      expect(response).to have_http_status(:bad_request)
      candidates('?filter[document_status]=rejected')
      expect(response).to have_http_status(:bad_request)
      %w[0 two].each do |number|
        candidates("?page[number]=#{number}")
        expect(response).to have_http_status(:bad_request)
        expect(response.parsed_body.dig('errors', 0, 'field')).to eq('page.number')
      end
    end

    it 'is refused to other staff, an Executive included' do
      candidates('', admin)

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'asking for a ZIP' do
    before { documents_on_file }

    it 'records the chosen candidates, audits it and queues the build', :aggregate_failures do
      expect { ask_for({ document_set: 'all', candidate_ids: [pending_assignment.candidate.public_id] }) }
        .to have_enqueued_job(Admin::DocumentDownloads::BuildArchiveJob)

      expect(response).to have_http_status(:created)
      expect(data.sole).to include('status' => 'queued', 'document_set' => 'all', 'candidate_set' => 'with_documents',
                                   'part_number' => 1, 'part_count' => 1, 'candidate_count' => 1,
                                   'estimated_byte_size' => 3000, 'filter_codes' => ['chosen'])
      expect(AuditEvent.where(action_code: 'candidate_documents_download_requested').sole.metadata)
        .to include('candidate_count' => 1, 'document_set' => 'all', 'candidate_set' => 'with_documents')
    end

    it 'keeps only the chosen document types, and only candidates who have one', :aggregate_failures do
      codes = [type_code('Passport'), type_code('CNIC'), " #{type_code('CNIC')} "]
      ask_for({ document_set: 'all', document_type_codes: codes })

      expect(response).to have_http_status(:created)
      expect(data.sole).to include('candidate_count' => 2, 'estimated_byte_size' => 8000)
      download = CandidateDocumentDownload.sole
      expect(download.document_type_codes).to eq([type_code('Passport'), type_code('CNIC')].sort)
      expect(data.sole['document_types'])
        .to match_array(%w[Passport CNIC].map { { 'code' => type_code(it), 'name' => it } })
      expect(AuditEvent.where(action_code: 'candidate_documents_download_requested').sole.metadata)
        .to include('document_type_codes' => download.document_type_codes)

      ask_for({ document_set: 'all', document_type_codes: [type_code('CNIC')] })
      expect(data.sole).to include('candidate_count' => 1, 'estimated_byte_size' => 1000)
    end

    it 'takes every document type when none is chosen', :aggregate_failures do
      ask_for({ document_set: 'all', document_type_codes: [] })

      expect(data.sole).to include('document_types' => [], 'estimated_byte_size' => 8000)
      expect(CandidateDocumentDownload.sole.document_type_codes).to eq([])
    end

    it 'refuses an unknown document type, or one nobody has', :aggregate_failures do
      ask_for({ document_set: 'all', document_type_codes: [type_code('CNIC'), 'no_such_type'] })
      expect(response).to have_http_status(:bad_request)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('document_download.document_type_codes')

      ask_for({ document_set: 'all', document_type_codes: [create(:document_type, name_en: 'Gamca medical').code] })
      expect(error_message).to eq('None of the chosen candidates has documents to download.')
      expect(CandidateDocumentDownload.count).to eq(0)
    end

    it 'keeps ticked candidates to the filtered list, and remembers the craft', :aggregate_failures do
      craft = verified_assignment.craft
      ids = [verified_assignment, pending_assignment].map { |assignment| assignment.candidate.public_id }

      ask_for({ document_set: 'all', candidate_ids: ids, filter: { craft_code: craft.code } })

      expect(data.sole['filter_codes']).to eq(['chosen'])
      expect(CandidateDocumentDownload.sole)
        .to have_attributes(candidate_ids: [verified_assignment.candidate_id], craft_name: craft.name_en)
    end

    it 'leaves out candidates without documents unless everyone is asked for', :aggregate_failures do
      ask_for({ document_set: 'all' })
      expect(CandidateDocumentDownload.sole.candidate_ids)
        .to eq([verified_assignment.candidate_id, pending_assignment.candidate_id])

      ask_for({ document_set: 'verified', candidate_set: 'everyone' })
      expect(data.sole).to include('candidate_set' => 'everyone', 'candidate_count' => 3)
    end

    it 'splits a long list into parts, in the list’s order', :aggregate_failures do
      stub_const('CandidateDocumentDownload::MAX_CANDIDATES', 2)

      expect { ask_for({ document_set: 'all', candidate_set: 'everyone' }) }
        .to have_enqueued_job(Admin::DocumentDownloads::BuildArchiveJob).twice

      expect(data.map { |part| part.values_at('part_number', 'part_count', 'candidate_count') })
        .to eq([[1, 2, 2], [2, 2, 1]])
      expect(data.pluck('group_id').uniq.size).to eq(1)
      expect(CandidateDocumentDownload.order(:part_number).map(&:candidate_ids))
        .to eq([[verified_assignment.candidate_id, pending_assignment.candidate_id], [empty_assignment.candidate_id]])
      expect(AuditEvent.where(action_code: 'candidate_documents_download_requested').count).to eq(2)
    end

    it 'takes everyone the filters match, naming the filters but not their values', :aggregate_failures do
      ask_for({ document_set: 'verified', search: 'Khan', filter: { document_status: 'verified' } })

      expect(data.sole).to include('candidate_count' => 1, 'estimated_byte_size' => 5000)
      expect(data.sole['filter_codes']).to contain_exactly('document_status', 'search')
      expect(CandidateDocumentDownload.sole.candidate_ids).to eq([verified_assignment.candidate_id])
    end

    it 'refuses nobody, nothing to download, too many, or an unknown set', :aggregate_failures do
      ask_for({ document_set: 'all', candidate_ids: [], candidate_set: 'everyone' })
      expect(error_message).to eq('No candidate matches this choice.')

      ask_for({ document_set: 'all', candidate_ids: [empty_assignment.candidate.public_id] })
      expect(error_message).to eq('None of the chosen candidates has documents to download.')

      stub_const('CandidateDocumentDownload::MAX_CANDIDATES', 1)
      stub_const('CandidateDocumentDownload::MAX_PARTS', 1)
      ask_for({ document_set: 'all' })
      expect(error_message).to eq('One request holds at most 1 candidates. Narrow the filters or tick candidates.')

      ask_for({ document_set: 'everything' })
      expect(response).to have_http_status(:bad_request)
      ask_for({ document_set: 'all', candidate_set: 'some' })
      expect(response).to have_http_status(:bad_request)
      expect(CandidateDocumentDownload.count).to eq(0)
    end

    it 'needs an Idempotency-Key and creates once per key', :aggregate_failures do
      post '/api/v1/admin/document_downloads', params: { document_download: { document_set: 'all' } }.to_json,
                                               headers: headers(developer)
      expect(response).to have_http_status(:bad_request)

      key = SecureRandom.uuid
      2.times { ask_for({ document_set: 'all' }, key:) }
      expect(CandidateDocumentDownload.count).to eq(1)
    end

    it 'is refused to other staff, an Executive included' do
      ask_for({ document_set: 'all' }, admin)

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'the built ZIP' do
    before { documents_on_file }

    def build_download(document_set, candidate_set: 'with_documents')
      ask_for({ document_set:, candidate_set: })
      perform_enqueued_jobs(only: Admin::DocumentDownloads::BuildArchiveJob)
      CandidateDocumentDownload.find_by!(public_id: data.first['id'])
    end

    it 'has a folder per candidate named Name_CNIC_FileNumber', :aggregate_failures do
      download = build_download('all')

      expect(download).to have_attributes(status: 'ready', processed_count: 2, file_count: 4)
      expect(download.expires_at).to be_within(1.minute).of(2.days.from_now)
      expect(files_in(download.archive.download)).to eq([
                                                          "#{folder(verified_assignment)}/CNIC.pdf",
                                                          "#{folder(verified_assignment)}/Passport - page 1.pdf",
                                                          "#{folder(verified_assignment)}/Passport - page 2.pdf",
                                                          "#{folder(pending_assignment)}/Passport.pdf"
                                                        ])
      expect(download.archive.filename.to_s).to eq("candidate-documents-#{Date.current.iso8601}.zip")
      expect(folder(pending_assignment)).to eq("Bilal Raza_#{pending_assignment.candidate.cnic}")
    end

    it 'holds only the chosen document types, in the same folders', :aggregate_failures do
      ask_for({ document_set: 'all', candidate_set: 'everyone', document_type_codes: [type_code('Passport')] })
      perform_enqueued_jobs(only: Admin::DocumentDownloads::BuildArchiveJob)
      download = CandidateDocumentDownload.sole

      expect(download).to have_attributes(status: 'ready', file_count: 3)
      expect(files_in(download.archive.download)).to eq([
                                                          "#{folder(verified_assignment)}/Passport - page 1.pdf",
                                                          "#{folder(verified_assignment)}/Passport - page 2.pdf",
                                                          "#{folder(pending_assignment)}/Passport.pdf"
                                                        ])
      expect(folders_in(download.archive.download))
        .to eq([pending_assignment, verified_assignment, empty_assignment].map { "#{folder(it)}/" }.sort)
    end

    it 'holds only verified documents when asked' do
      download = build_download('verified')

      expect(entries(download.archive.download)).to all(start_with(folder(verified_assignment)))
    end

    it 'gives everyone a folder, empty when they have nothing, when asked', :aggregate_failures do
      download = build_download('verified', candidate_set: 'everyone')

      everyone = [pending_assignment, verified_assignment, empty_assignment].map { "#{folder(it)}/" }
      expect(folders_in(download.archive.download)).to eq(everyone.sort)
      expect(files_in(download.archive.download)).to all(start_with(folder(verified_assignment)))
    end

    it 'names the ZIP after the craft filtered on' do
      craft = verified_assignment.craft
      craft.update!(name_en: 'Fitter Mech')

      ask_for({ document_set: 'all', filter: { craft_code: craft.code } })
      perform_enqueued_jobs(only: Admin::DocumentDownloads::BuildArchiveJob)

      expect(CandidateDocumentDownload.sole.archive.filename.to_s)
        .to eq("candidate-documents-Fitter-Mech-#{Date.current.iso8601}.zip")
    end

    it 'names each part’s ZIP after its part' do
      stub_const('CandidateDocumentDownload::MAX_CANDIDATES', 1)

      build_download('all')

      expect(CandidateDocumentDownload.order(:part_number).map { it.archive.filename.to_s })
        .to eq(%w[1 2].map { "candidate-documents-#{Date.current.iso8601}-part-#{it}-of-2.zip" })
    end

    it 'is marked failed when the build breaks' do
      allow(Admin::DocumentDownloads::ArchiveWriter).to receive(:new).and_raise(IOError)

      expect { build_download('all') }.to raise_error(IOError)
      expect(CandidateDocumentDownload.sole.status).to eq('failed')
    end

    it 'shows its progress and lists it in the history', :aggregate_failures do
      download = build_download('all')

      get "/api/v1/admin/document_downloads/#{download.public_id}", headers: headers(developer)
      expect(data).to include('status' => 'ready', 'processed_count' => 2, 'file_count' => 4)

      get '/api/v1/admin/document_downloads', headers: headers(developer)
      expect(data.pluck('id')).to eq([download.public_id])
      expect(response.parsed_body.dig('meta', 'pagination', 'total_count')).to eq(1)
    end

    it 'gives a short-lived link each time, audited', :aggregate_failures do
      download = build_download('all')

      post "/api/v1/admin/document_downloads/#{download.public_id}/access", headers: headers(developer)

      expect(response).to have_http_status(:ok)
      expect(response.headers['Cache-Control']).to include('no-store')
      expect(data['url']).to include('/rails/active_storage/blobs/proxy/')
      expect(Time.zone.parse(data['expires_at'])).to be_within(1.minute).of(5.minutes.from_now)
      expect(AuditEvent.where(action_code: 'candidate_documents_download_accessed').count).to eq(1)
    end

    it 'gives no link once expired, and the purge deletes the file', :aggregate_failures do
      download = build_download('all')
      download.update!(expires_at: 1.minute.ago)

      post "/api/v1/admin/document_downloads/#{download.public_id}/access", headers: headers(developer)
      expect(error_message).to start_with('This download is not available.')

      Admin::DocumentDownloads::PurgeExpiredJob.perform_now
      expect(download.reload).to have_attributes(status: 'expired')
      expect(download.archive).not_to be_attached
    end
  end

  describe 'the history' do
    it 'shows only the selected campaign’s downloads' do
      campaign = create(:campaign, country: verified_assignment.country)
      mine = create_download(campaign)
      create_download(create(:campaign, country: verified_assignment.country))
      developer.update!(selected_campaign: campaign)

      get '/api/v1/admin/document_downloads', headers: headers(developer)

      expect(data.pluck('id')).to eq([mine.public_id])
    end

    it 'lists the newest request first, its parts together in order' do
      older = create_download(nil)
      parts = [2, 1].map { |number| create_download(nil, group_id: 'g-1', part_number: number, part_count: 2) }

      get '/api/v1/admin/document_downloads', headers: headers(developer)

      expect(data.pluck('id')).to eq([parts.last.public_id, parts.first.public_id, older.public_id])
      expect(data.first).to include('group_id' => 'g-1', 'part_number' => 1)
    end

    it 'marks a build that never finished as failed' do
      stuck = create_download(nil, status: 'building', created_at: 7.hours.ago)

      Admin::DocumentDownloads::PurgeExpiredJob.perform_now

      expect(stuck.reload.status).to eq('failed')
    end

    describe 'asking again' do
      def retry_download(download, user = developer, key: SecureRandom.uuid)
        post "/api/v1/admin/document_downloads/#{download.public_id}/retry",
             headers: headers(user, 'Idempotency-Key' => key)
      end

      it 'queues a new ZIP of the same candidates for a failed one, and audits it', :aggregate_failures do
        failed = create_download(nil, status: 'failed', group_id: 'g-1', part_number: 2, part_count: 2,
                                      candidate_set: 'everyone', document_set: 'verified', filter_codes: ['chosen'])

        expect { retry_download(failed) }.to have_enqueued_job(Admin::DocumentDownloads::BuildArchiveJob)

        expect(response).to have_http_status(:created)
        expect(data).to include('status' => 'queued', 'part_number' => 1, 'part_count' => 1,
                                'document_set' => 'verified', 'candidate_set' => 'everyone',
                                'candidate_count' => 1, 'filter_codes' => ['chosen'])
        expect(data['group_id']).not_to eq('g-1')
        expect(CandidateDocumentDownload.find_by!(public_id: data['id']).candidate_ids)
          .to eq(failed.candidate_ids)
        expect(AuditEvent.where(action_code: 'candidate_documents_download_retried').sole.metadata)
          .to include('retry_of_id' => failed.id, 'candidate_count' => 1)
      end

      it 'asks again for the same document types, naming them', :aggregate_failures do
        type = create(:document_type, name_en: 'PCC')
        failed = create_download(nil, status: 'failed', document_type_codes: [type.code, 'retired_type'])

        retry_download(failed)

        expect(data['document_types']).to eq([{ 'code' => type.code, 'name' => 'PCC' },
                                              { 'code' => 'retired_type', 'name' => 'retired_type' }])
        expect(CandidateDocumentDownload.find_by!(public_id: data['id']).document_type_codes)
          .to eq([type.code, 'retired_type'])
        expect(AuditEvent.where(action_code: 'candidate_documents_download_retried').sole.metadata)
          .to include('document_type_codes' => [type.code, 'retired_type'])
      end

      it 'accepts an expired or deleted ZIP, even one still marked ready past its time', :aggregate_failures do
        [{ status: 'ready', expires_at: 1.hour.ago }, { status: 'deleted' }].each do |attributes|
          retry_download(create_download(nil, **attributes))

          expect(response).to have_http_status(:created)
        end
      end

      it 'refuses a ZIP that is queued, building or still available', :aggregate_failures do
        %w[queued building ready].each do |status|
          download = create_download(nil, status:, expires_at: 1.day.from_now)

          retry_download(download)

          expect(response).to have_http_status(:unprocessable_content)
          expect(error_message).to eq('Only a failed, expired or deleted download can be asked for again.')
        end
      end

      it 'needs an Idempotency-Key, and replays the same answer for the same one', :aggregate_failures do
        failed = create_download(nil, status: 'failed')
        post "/api/v1/admin/document_downloads/#{failed.public_id}/retry", headers: headers(developer)
        expect(response).to have_http_status(:bad_request)

        retry_download(failed, key: 'same')
        retry_download(failed, key: 'same')

        expect(response.headers['Idempotency-Replayed']).to eq('true')
        expect(CandidateDocumentDownload.count).to eq(2)
      end

      it 'is not for staff without the permission' do
        retry_download(create_download(nil, status: 'failed'), admin)

        expect(response).to have_http_status(:forbidden)
      end

      it 'is not found for an unknown download' do
        post "/api/v1/admin/document_downloads/#{SecureRandom.uuid}/retry",
             headers: headers(developer, 'Idempotency-Key' => SecureRandom.uuid)

        expect(response).to have_http_status(:not_found)
      end
    end

    describe 'deleting a ready ZIP' do
      def delete_download(download, user = developer)
        delete "/api/v1/admin/document_downloads/#{download.public_id}", headers: headers(user)
      end

      def ready_download
        create_download(nil, status: 'ready', byte_size: 3, expires_at: 1.day.from_now).tap do |download|
          download.archive.attach(io: StringIO.new('zip'), filename: 'a.zip', content_type: 'application/zip')
        end
      end

      it 'removes the file at once, keeps the row as history and audits it', :aggregate_failures do
        download = ready_download
        blob_id = download.archive.blob.id

        delete_download(download)

        expect(response).to have_http_status(:ok)
        expect(data).to include('id' => download.public_id, 'status' => 'deleted', 'byte_size' => 3)
        expect(download.reload.archive).not_to be_attached
        expect(ActiveStorage::Blob.exists?(blob_id)).to be(false)
        expect(AuditEvent.where(action_code: 'candidate_documents_download_deleted').sole.metadata)
          .to include('candidate_count' => 1, 'document_set' => 'all', 'byte_size' => 3)
      end

      it 'can no longer be downloaded, and can be asked for again', :aggregate_failures do
        download = ready_download
        delete_download(download)

        post "/api/v1/admin/document_downloads/#{download.public_id}/access", headers: headers(developer)
        expect(response).to have_http_status(:unprocessable_content)

        post "/api/v1/admin/document_downloads/#{download.public_id}/retry",
             headers: headers(developer, 'Idempotency-Key' => SecureRandom.uuid)
        expect(response).to have_http_status(:created)
      end

      it 'refuses a ZIP that is not ready, or already deleted', :aggregate_failures do
        %w[queued building failed expired deleted].each do |status|
          delete_download(create_download(nil, status:))

          expect(response).to have_http_status(:unprocessable_content)
          expect(error_message).to eq('Only a ready download can be deleted.')
        end
      end

      it 'is not for staff without the permission, nor for an unknown download', :aggregate_failures do
        delete_download(ready_download, admin)
        expect(response).to have_http_status(:forbidden)

        delete "/api/v1/admin/document_downloads/#{SecureRandom.uuid}", headers: headers(developer)
        expect(response).to have_http_status(:not_found)
      end

      it 'needs its own permission on top of the page’s, which a developer can grant', :aggregate_failures do
        grant = ->(code) { grant_permission!('executive', code) }
        download = ready_download

        grant.call('download_candidate_documents')
        delete_download(download, admin)
        expect(response).to have_http_status(:forbidden)
        expect(download.reload.status).to eq('ready')

        grant.call('delete_candidate_document_zips')
        delete_download(download, admin)
        expect(response).to have_http_status(:ok)
        expect(download.reload.status).to eq('deleted')
      end

      it 'takes delete on bulk downloads, which only a Super User starts with' do
        expect(Access::PermissionMap.module_level_for('delete_candidate_document_zips')).to eq(%w[bulk_downloads
                                                                                                  delete])
        holders = %w[super_user business_unit_admin executive].index_with do |code|
          create(:user, role: code).permission?('delete_candidate_document_zips')
        end
        expect(holders).to eq('super_user' => true, 'business_unit_admin' => false, 'executive' => false)
      end

      it 'leaves the ZIP ready when its file cannot be removed', :aggregate_failures do
        download = ready_download
        allow_any_instance_of(ActiveStorage::Attached::One).to receive(:purge).and_raise(StandardError, 'storage down') # rubocop:disable RSpec/AnyInstance

        expect { delete_download(download) }.not_to(change { download.reload.status })
        expect(response).to have_http_status(:internal_server_error)
      end
    end

    def create_download(campaign, **attributes)
      CandidateDocumentDownload.create!(requested_by: developer, campaign:, document_set: 'all',
                                        candidate_ids: [verified_assignment.candidate_id], candidate_count: 1,
                                        **attributes)
    end
  end

  describe 'one candidate’s documents' do
    def archive(assignment, user = developer)
      get "/api/v1/admin/candidates/#{assignment.candidate.public_id}/document_archive", headers: headers(user)
    end

    it 'downloads them as a ZIP straight away, audited', :aggregate_failures do
      documents_on_file

      archive(verified_assignment)

      expect(response).to have_http_status(:ok)
      expect(response.headers['Content-Disposition']).to include("#{folder(verified_assignment)}.zip")
      expect(files_in(response.body).size).to eq(3)
      expect(AuditEvent.where(action_code: 'candidate_documents_archive_downloaded').sole.metadata)
        .to eq('file_count' => 3)
    end

    it 'says when there is nothing to download' do
      archive(verified_assignment)

      expect(error_message).to eq('This candidate has no submitted documents to download.')
    end

    it 'is refused to other staff, an Executive included' do
      archive(verified_assignment, admin)

      expect(response).to have_http_status(:forbidden)
    end
  end
end
