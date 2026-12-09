# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 Admin Contact SMS', type: :request do
  include ActiveJob::TestHelper

  before do
    ensure_staff_authorization_reference_data!
    create(:sms_template, message_code: 'registered', template_id_en: '20001', template_id_ur: '20002')
  end

  let(:developer) { create(:user, role: 'developer') }
  # Staff without the bulk communications module: an Executive, by default.
  let(:admin) { create(:user, role: 'executive') }

  def headers(user, extra = {})
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }
    { 'Authorization' => "Bearer #{response.parsed_body.dig('data', 'access_token')}" }.merge(extra)
  end

  def json_headers(user, extra = {}) = headers(user, { 'Content-Type' => 'application/json' }.merge(extra))

  def csv_file(content, name: 'contacts.csv')
    Rack::Test::UploadedFile.new(StringIO.new(content), 'text/csv', original_filename: name)
  end

  def xlsx_file(rows)
    package = Axlsx::Package.new
    package.workbook.add_worksheet(name: 'Contacts') { |sheet| rows.each { |row| sheet.add_row(row) } }
    file = Tempfile.new(%w[contacts .xlsx])
    package.serialize(file.path)
    Rack::Test::UploadedFile.new(file.path, 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                                 original_filename: 'contacts.xlsx')
  end

  def upload(user, file, group_name: 'Olayan Electricians', group_id: nil)
    post '/api/v1/admin/sms_contact_imports',
         params: { sms_contact_import: { file:, group_name:, group_id: }.compact }, headers: headers(user)
    response.parsed_body['data']
  end

  def name_template
    SmsTemplate.create!(message_code: 'job_offer', custom: true, name_en: 'Job offer', custom_variables: %w[name],
                        template_id_en: '20010', enabled: false)
  end

  def contacts_page(params = {})
    get '/api/v1/admin/sms_contacts', params:, headers: headers(developer)
    response.parsed_body
  end

  describe 'uploading contacts into a group' do
    it 'imports an Excel file into a new group, keeping one contact per number and reporting left-out rows' do
      rows = [
        ['Mobile Number', 'Name', 'CNIC', 'Passport', 'Campaign', 'Notes'],
        [3_001_234_567, 'Ali Khan', '35202-1234567-1', 'ab1234567', 'Olayan 2026', 'ignored'],
        ['0300-1234567', 'Same Number', nil, nil, nil, nil],
        ['12345', 'Too Short', nil, nil, nil, nil],
        [nil, 'No Number', nil, nil, nil, nil],
        [nil, nil, nil, nil, nil, nil],
        ['+92 321 7654321', nil, nil, nil, nil, nil]
      ]
      import = upload(developer, xlsx_file(rows))

      expect(response).to have_http_status(:created)
      expect(import).to include('source_filename' => 'contacts.xlsx', 'total_rows' => 5, 'valid_rows' => 2,
                                'invalid_rows' => 3, 'new_contacts' => 2)
      expect(import.dig('group', 'name')).to eq('Olayan Electricians')
      expect(SmsContact.order(:mobile_number).pluck(:mobile_number, :full_name, :passport_number))
        .to eq([['+923001234567', 'Ali Khan', 'AB1234567'], ['+923217654321', nil, nil]])
      expect(SmsContactGroup.sole.contacts.count).to eq(2)

      get "/api/v1/admin/sms_contact_imports/#{import['id']}/rows", params: { filter: { status: 'invalid' } },
                                                                    headers: headers(developer)
      expect(response.parsed_body['data'].pluck('row_number', 'error_code')).to eq(
        [[3, 'duplicate_mobile_number'], [4, 'mobile_number_invalid'], [5, 'mobile_number_missing']]
      )
      expect(AuditEvent.find_by!(action_code: 'sms_contacts_imported')).to have_attributes(actor: developer)
    end

    it 'adds a number already in the book to another group, updating it from the newer file, like WhatsApp' do
      first = upload(developer, csv_file("mobile,name,campaign\n03001112222,Ali,Olayan\n"), group_name: 'Olayan')
      second = upload(developer, csv_file("phone,name\n0300 1112222,Ali Khan\n03003334444,\n"),
                      group_id: nil, group_name: 'olayan ')

      expect(second.dig('group', 'id')).to eq(first.dig('group', 'id'))
      expect(second['new_contacts']).to eq(1)

      upload(developer, csv_file("mobile\n03001112222\n"), group_name: 'Drivers')

      contact = SmsContact.find_by!(mobile_number: '+923001112222')
      expect(contact).to have_attributes(full_name: 'Ali Khan', campaign_name: 'Olayan')
      expect(contact.groups.pluck(:name)).to contain_exactly('Olayan', 'Drivers')
      expect(SmsContact.count).to eq(2)
    end

    it 'needs a group, and refuses a file without a mobile number column or of another type' do
      upload(developer, csv_file("mobile\n03001112222\n"), group_name: nil)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('sms_contact_import.group_name')

      upload(developer, csv_file("name,cnic\nAli,123\n"))
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('sms_contact_import.file')

      upload(developer, csv_file("mobile\n0300\n", name: 'contacts.txt'))
      expect(response.parsed_body.dig('errors', 0, 'message')).to eq('Upload an Excel (.xlsx) or CSV file.')
      expect(SmsContact.count).to eq(0)
    end

    it 'uploads into an existing group by its id, and refuses an unknown group' do
      first = upload(developer, csv_file("mobile\n03001112222\n"), group_name: 'Shortlist')
      upload(developer, csv_file("mobile\n03003334444\n"), group_name: nil, group_id: first.dig('group', 'id'))
      expect(SmsContactGroup.sole.contacts.count).to eq(2)

      upload(developer, csv_file("mobile\n03005556666\n"), group_name: nil, group_id: SecureRandom.uuid)
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('sms_contact_import.group_id')
    end

    it 'is refused to staff without send_contact_sms, an Executive included' do
      upload(admin, csv_file("mobile\n03001112222\n"))

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'groups' do
    it 'creates, renames and deletes a group, and removes a member while the contact stays' do
      upload(developer, csv_file("mobile\n03001112222\n03003334444\n"), group_name: 'Shortlist')
      group = SmsContactGroup.sole

      get '/api/v1/admin/sms_contact_groups', headers: headers(developer)
      expect(response.parsed_body['data'].sole).to include('name' => 'Shortlist', 'member_count' => 2)

      patch "/api/v1/admin/sms_contact_groups/#{group.public_id}",
            params: { sms_contact_group: { name: 'Final shortlist' } }.to_json, headers: json_headers(developer)
      expect(response.parsed_body['data']).to include('name' => 'Final shortlist', 'member_count' => 2)

      contact = SmsContact.find_by!(mobile_number: '+923001112222')
      delete "/api/v1/admin/sms_contact_groups/#{group.public_id}/members/#{contact.public_id}",
             headers: headers(developer)
      expect(response).to have_http_status(:no_content)
      expect(group.contacts.count).to eq(1)

      post '/api/v1/admin/sms_contact_groups', params: { sms_contact_group: { name: 'final SHORTLIST' } }.to_json,
                                               headers: json_headers(developer)
      expect(response).to have_http_status(:unprocessable_content)

      delete "/api/v1/admin/sms_contact_groups/#{group.public_id}", headers: headers(developer)
      expect(response).to have_http_status(:no_content)
      expect(SmsContactGroup.count).to eq(0)
      expect(SmsContact.count).to eq(2)

      get '/api/v1/admin/sms_contact_imports', headers: headers(developer)
      expect(response.parsed_body['data'].sole['group']).to eq('id' => nil, 'name' => 'Shortlist')
    end
  end

  describe 'adding, changing and removing one contact' do
    def add(attributes, user = developer)
      post '/api/v1/admin/sms_contacts', params: { sms_contact: attributes }.to_json, headers: json_headers(user)
    end

    def change(contact, attributes)
      patch "/api/v1/admin/sms_contacts/#{contact.public_id}", params: { sms_contact: attributes }.to_json,
                                                               headers: json_headers(developer)
    end

    def remove(contact, user = developer)
      delete "/api/v1/admin/sms_contacts/#{contact.public_id}", headers: headers(user)
    end

    def text_the_first_of_two
      upload(developer, csv_file("mobile,name\n03001112222,Ali\n03003334444,Bilal\n"), group_name: 'Olayan')
      post '/api/v1/admin/sms_contact_batches',
           params: { sms_batch: { message_code: 'registered', locale: 'en', limit: 1 } }.to_json,
           headers: json_headers(developer, 'Idempotency-Key' => SecureRandom.uuid)
      SmsContactDelivery.sole
    end

    def data = response.parsed_body['data']

    def error = response.parsed_body.dig('errors', 0, 'message')

    let(:group) { SmsContactGroup.create!(name: 'Welders', created_by: developer) }

    it 'adds a contact from just a mobile number, in the same +92 form an upload saves', :aggregate_failures do
      add({ mobile_number: '0300 1234567' })

      expect(response).to have_http_status(:created)
      expect(data).to include('mobile_number' => '+923001234567', 'full_name' => nil, 'cnic' => nil, 'groups' => [])
      expect(AuditEvent.where(action_code: 'sms_contact_created').sole.metadata.to_s).not_to include('3001234567')
    end

    it 'saves the optional values and groups, showing the CNIC and passport in full' do
      add({ mobile_number: '3001234567', full_name: '  Ali   Khan ', cnic: '35202-1234567-1',
            passport_number: 'ab1234567', campaign_name: 'Olayan', group_ids: [group.public_id] })

      expect(data).to include('full_name' => 'Ali Khan', 'cnic' => '35202-1234567-1',
                              'passport_number' => 'AB1234567', 'campaign_name' => 'Olayan',
                              'groups' => [{ 'id' => group.public_id, 'name' => 'Welders' }])
    end

    it 'refuses a missing, foreign or already saved number', :aggregate_failures do
      add({ mobile_number: '03001234567' })

      { '' => 'Enter the mobile number.', '+44 7700 900123' => /Pakistani mobile number/,
        'abc' => /Pakistani mobile number/, '+92 300 1234567' => /already in your contacts/ }.each do |number, message|
        add({ mobile_number: number, full_name: 'Someone' })
        expect(response).to have_http_status(:unprocessable_content)
        expect(error).to match(message)
      end
      add({ mobile_number: '03007654321', group_ids: [SecureRandom.uuid] })
      expect(response).to have_http_status(:unprocessable_content)
      expect(SmsContact.count).to eq(1)
    end

    it 'changes what is sent, clears what is blank, keeps the rest and moves groups', :aggregate_failures do
      add({ mobile_number: '03001234567', full_name: 'Ali', cnic: '35202-1234567-1', group_ids: [group.public_id] })
      other = SmsContactGroup.create!(name: 'Drivers', created_by: developer)

      change(SmsContact.sole, { mobile_number: '03007654321', full_name: '', group_ids: [other.public_id] })

      expect(response).to have_http_status(:ok)
      expect(data).to include('mobile_number' => '+923007654321', 'full_name' => nil, 'cnic' => '35202-1234567-1')
      expect(data['groups'].pluck('name')).to eq(['Drivers'])
      expect(AuditEvent.where(action_code: 'sms_contact_updated').sole.metadata['changed_fields'])
        .to eq(%w[full_name groups mobile_number])
    end

    it 'takes a contact out of every group, refuses a blank number and audits only real changes',
       :aggregate_failures do
      add({ mobile_number: '03001234567', group_ids: [group.public_id] })
      contact = SmsContact.sole

      2.times { change(contact, { group_ids: [] }) }
      expect(data['groups']).to eq([])
      change(contact, { mobile_number: ' ' })

      expect(response).to have_http_status(:unprocessable_content)
      expect(AuditEvent.where(action_code: 'sms_contact_updated').count).to eq(1)
    end

    it 'removes a contact, keeping its SMS in the batch and not sending one that waits', :aggregate_failures do
      remove(text_the_first_of_two.sms_contact)

      expect(response).to have_http_status(:no_content)
      expect(SmsContact.count).to eq(1)
      expect(SmsContactDelivery.sole).to have_attributes(sms_contact_id: nil, status: 'skipped',
                                                         error_code: 'contact_removed')
      expect(BulkSmsBatch.sole.status_counts).to include('skipped' => 1, 'pending' => 0)
      expect(AuditEvent.where(action_code: 'sms_contact_removed').count).to eq(1)
    end

    it 'still offers a message to everyone else after a texted contact is removed', :aggregate_failures do
      delivery = text_the_first_of_two
      delivery.update!(status: 'sent')

      remove(delivery.sms_contact)

      expect(contacts_page(message_code: 'registered')['meta']['summary'])
        .to include('matching' => 1, 'sent' => 0, 'remaining' => 1)
      expect(delivery.reload.status).to eq('sent')
    end

    it 'is refused to staff without send_contact_sms', :aggregate_failures do
      add({ mobile_number: '03001234567' }, admin)
      expect(response).to have_http_status(:forbidden)

      remove(SmsContact.create!(mobile_number: '+923001234567', created_by: developer), admin)

      expect(response).to have_http_status(:forbidden)
      expect(SmsContact.count).to eq(1)
    end
  end

  describe 'choosing who to text' do
    before do
      upload(developer, csv_file("mobile,name,campaign\n03001112222,Ali Khan,Olayan\n03003334444,,Olayan\n"),
             group_name: 'Olayan')
      upload(developer, csv_file("mobile,name\n03005556666,Bilal\n"), group_name: 'Drivers')
    end

    it 'filters by groups, search and campaign, and says who a message can still reach' do
      olayan = SmsContactGroup.find_by!(name: 'Olayan').public_id
      drivers = SmsContactGroup.find_by!(name: 'Drivers').public_id

      expect(contacts_page['data'].size).to eq(3)
      expect(contacts_page(group_ids: [olayan])['data'].pluck('mobile_number'))
        .to contain_exactly('+923001112222', '+923003334444')
      expect(contacts_page(group_ids: [olayan, drivers])['meta']['summary']).to eq('matching' => 3)
      expect(contacts_page(search: '0300 555')['data'].pluck('full_name')).to eq(['Bilal'])
      expect(contacts_page(search: 'ali')['data'].pluck('full_name')).to eq(['Ali Khan'])
      expect(contacts_page(campaign: 'Olayan')['data'].size).to eq(2)

      name_template
      page = contacts_page(group_ids: [olayan], message_code: 'job_offer')
      summary = { 'matching' => 2, 'sent' => 0, 'remaining' => 1, 'missing_name' => 1 }
      expect(page['meta']).to include('summary' => summary, 'campaigns' => ['Olayan'], 'batch_limit' => 500)
      expect(page['data'].first).to include('sms_state' => 'not_sent',
                                            'groups' => [{ 'id' => olayan,
                                                           'name' => 'Olayan' }])
    end

    it 'lists the messages contacts can be sent, and refuses an unknown sent mode' do
      name_template
      create(:sms_template, message_code: 'medical_appointment', template_id_en: '20003')

      get '/api/v1/admin/sms_contacts/templates', headers: headers(developer)
      expect(response.parsed_body['data'].pluck('message_code')).to contain_exactly('registered', 'job_offer')

      contacts_page(message_code: 'registered', sent: 'sometimes')
      expect(response).to have_http_status(:bad_request)
    end

    def send_batch(body, key: SecureRandom.uuid)
      post '/api/v1/admin/sms_contact_batches', params: { sms_batch: body }.to_json,
                                                headers: json_headers(developer, 'Idempotency-Key' => key)
    end

    it 'texts a whole group, paced, sends them, and never twice' do
      olayan = SmsContactGroup.find_by!(name: 'Olayan').public_id

      travel_to(Time.zone.parse('2026-12-02 10:00')) do
        send_batch({ message_code: 'registered', locale: 'ur', limit: 500, group_ids: [olayan] })
      end

      expect(response).to have_http_status(:created)
      expect(response.parsed_body['data']).to include('selected_count' => 2,
                                                      'filters' => include('group_ids' => [olayan]))
      expect(enqueued_jobs.pluck(:job)).to all(eq(SmsContacts::DeliveryJob))
      send_times = enqueued_jobs.pluck(:at).compact
      expect(send_times.max - send_times.min).to eq(3.0)

      with_env('SMS_PROVIDER' => 'test') { perform_enqueued_jobs }
      expect(SmsContactDelivery.pluck(:status, :locale)).to all(eq(%w[sent ur]))
      expect(contacts_page(group_ids: [olayan], message_code: 'registered', sent: 'sent')['data'].pluck('sms_state'))
        .to all(eq('sent'))

      send_batch({ message_code: 'registered', locale: 'ur', limit: 500, group_ids: [olayan] })
      expect(response).to have_http_status(:unprocessable_content)

      get '/api/v1/admin/sms_contact_batches', headers: headers(developer)
      expect(response.parsed_body['data'].sole.dig('counts', 'sent')).to eq(2)
    end

    it 'texts only the ticked contacts, only those with a name for a message that uses it, in a language it has' do
      name_template
      ali = SmsContact.find_by!(mobile_number: '+923001112222').public_id
      unnamed = SmsContact.find_by!(mobile_number: '+923003334444').public_id

      send_batch({ message_code: 'job_offer', locale: 'ur', limit: 10, contact_ids: [ali] })
      expect(response.parsed_body.dig('errors', 0, 'field')).to eq('sms_batch.locale')

      send_batch({ message_code: 'job_offer', locale: 'en', limit: 10, contact_ids: [ali, unnamed] })
      expect(response).to have_http_status(:created)
      expect(SmsContactDelivery.sole).to have_attributes(variables: { 'name' => 'Ali Khan' })
    end

    it 'keeps contact batches off the candidate Bulk SMS page' do
      send_batch({ message_code: 'registered', locale: 'en', limit: 1 })

      get '/api/v1/admin/bulk_sms', headers: headers(developer)
      expect(response.parsed_body['data']).to be_empty
    end
  end
end
