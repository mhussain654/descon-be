# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::DocumentDownloads::CreateService do
  include ActiveJob::TestHelper

  let(:actor) { create(:user, role: 'developer') }
  let(:passport) { create(:document_type, name_en: 'Passport') }
  let(:ppc) { create(:document_type, name_en: 'PPC') }
  let(:with_passport) { create(:candidate_assignment) }
  let(:with_ppc) { create(:candidate_assignment) }

  def submit(assignment, type, bytes)
    document = create(:candidate_document, candidate_assignment: assignment, document_type: type,
                                           status_code: 'under_verification')
    document.files.each { |file| file.update!(byte_size: bytes) }
    submission = CandidateDocumentSubmission.find_by(candidate_assignment: assignment) ||
                 create(:candidate_document_submission, candidate_assignment: assignment)
    create(:candidate_document_submission_item, candidate_document_submission: submission, candidate_document: document)
  end

  def choice(document_type_codes, candidate_set: 'with_documents')
    candidates = Admin::DocumentDownloads::CandidateQuery.new(scope: Candidate.all, params: {}).scope
    described_class::Choice.new(candidates:, document_set: 'all', candidate_set:, filter_codes: [],
                                craft_name: nil, document_type_codes:)
  end

  def call(document_type_codes, **)
    described_class.call(actor:, campaign: nil, choice: choice(document_type_codes, **), request_id: 'req-1')
  end

  before do
    ensure_staff_authorization_reference_data!
    submit(with_passport, passport, 2000)
    submit(with_ppc, ppc, 500)
  end

  it 'keeps only candidates with a chosen type, sized by those types alone', :aggregate_failures do
    download = call([ppc.code]).sole

    expect(download).to have_attributes(candidate_ids: [with_ppc.candidate_id], document_type_codes: [ppc.code],
                                        estimated_byte_size: 500 * with_ppc.candidate_documents.sole.files.size)
    expect(AuditEvent.sole.metadata).to include('document_type_codes' => [ppc.code])
  end

  it 'takes every type when none is chosen' do
    download = call(nil).sole

    expect(download).to have_attributes(candidate_count: 2, document_type_codes: [])
  end

  it 'gives everyone else an empty folder when asked, still keeping the chosen types' do
    download = call([passport.code], candidate_set: 'everyone').sole

    expect(download).to have_attributes(candidate_count: 2, document_type_codes: [passport.code])
  end

  it 'refuses an unknown type before recording anything', :aggregate_failures do
    expect { call([passport.code, 'nope']) }.to raise_error(InvalidQueryParameterError) { |error|
      expect(error.field).to eq('document_download.document_type_codes')
    }
    expect(CandidateDocumentDownload.count).to eq(0)
  end

  it 'refuses a type nobody has' do
    expect { call([create(:document_type).code]) }
      .to raise_error(ValidationError, 'None of the chosen candidates has documents to download.')
  end
end
