# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 Admin app notifications', type: :request do
  before { ensure_staff_authorization_reference_data! }

  let(:developer) { create(:user, role: 'developer') }
  # Sending to every candidate is global (global_announcements), which a
  # Business Unit Admin lacks by default; the switch is a setting.
  let(:admin) { create(:user, role: 'business_unit_admin') }
  let(:candidate) { create(:candidate) }
  let!(:assignment) { create(:candidate_assignment, candidate:) }

  def headers(user, extra = {})
    post '/api/v1/auth/login', params: { auth: { email: user.email, password: 'Password123!' } }
    { 'Authorization' => "Bearer #{response.parsed_body.dig('data', 'access_token')}",
      'Content-Type' => 'application/json' }.merge(extra)
  end

  def switch_on! = AppFeatureSetting.current.update!(in_app_notifications_enabled: true)

  def content = { title_en: 'Office closed', body_en: 'Our office is closed on Friday.' }

  def send_message(user = developer, attributes = content, key: SecureRandom.uuid)
    post '/api/v1/admin/app_announcements', params: { app_announcement: attributes }.to_json,
                                            headers: headers(user, 'Idempotency-Key' => key)
  end

  def data = response.parsed_body['data']

  def error_message = response.parsed_body.dig('errors', 0, 'message')

  describe 'the notification switch' do
    def switch(value, user = developer)
      patch '/api/v1/admin/app_notification_setting',
            params: { app_notification_setting: { in_app_enabled: value } }.to_json, headers: headers(user)
    end

    it 'starts off and is turned on by a developer, audited once per change' do
      get '/api/v1/admin/app_notification_setting', headers: headers(developer)
      expect(data).to eq('in_app_enabled' => false, 'bell_enabled' => true, 'tab_enabled' => false)

      expect { 2.times { switch(true) } }
        .to change { AuditEvent.where(action_code: 'app_notification_setting_updated').count }.by(1)

      expect(data).to include('in_app_enabled' => true)
      expect(AppFeatureSetting.current.updated_by).to eq(developer)
    end

    it 'sets where the app shows them, each on its own' do
      change = lambda do |switches|
        patch '/api/v1/admin/app_notification_setting',
              params: { app_notification_setting: switches }.to_json, headers: headers(developer)
      end

      change.call({ tab_enabled: true })
      expect(data).to eq('in_app_enabled' => false, 'bell_enabled' => true, 'tab_enabled' => true)

      change.call({ bell_enabled: false })
      expect(data).to eq('in_app_enabled' => false, 'bell_enabled' => false, 'tab_enabled' => true)
      expect(AuditEvent.where(action_code: 'app_notification_setting_updated').order(:id).last.metadata['changes'])
        .to eq('notification_bell_enabled' => [true, false])

      change.call({ tab_enabled: 'yes' })
      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'refuses anything but true or false' do
      switch('yes')

      expect(response).to have_http_status(:unprocessable_content)
      expect(AppFeatureSetting.current.in_app_notifications_enabled).to be(false)
    end

    it 'is refused to other staff, a Business Unit Admin included' do
      switch(true, admin)

      expect(response).to have_http_status(:forbidden)
      expect(AppFeatureSetting.current.in_app_notifications_enabled).to be(false)
    end

    it 'separates reading for message composition from changing notification settings' do
      grant_permission!(admin.role, 'manage_app_notifications')

      get '/api/v1/admin/app_notification_setting', headers: headers(admin)
      expect(response).to have_http_status(:ok)

      switch(true, admin)
      expect(response).to have_http_status(:forbidden)

      grant_permission!(admin.role, 'manage_app_notification_settings')
      switch(true, admin)
      expect(response).to have_http_status(:ok)
      expect(AppFeatureSetting.current.in_app_notifications_enabled).to be(true)
    end
  end

  describe 'who received a message' do
    before { switch_on! }

    def recipients(announcement_id, user = developer, query = '')
      get "/api/v1/admin/app_announcements/#{announcement_id}/recipients#{query}", headers: headers(user)
    end

    def sent_to_two
      candidate.update!(full_name: 'Zahid Ali')
      create(:candidate_assignment, candidate: create(:candidate, full_name: 'Ahmed Khan'))
      send_message(developer, { title_en: 'Office closed', body_en: 'Closed Friday', body_ur: 'جمعہ کو بند' })
      data['id']
    end

    it 'lists each candidate by name with their number, the message and when', :aggregate_failures do
      id = sent_to_two

      recipients(id)

      expect(response).to have_http_status(:ok)
      expect(response.headers['Cache-Control']).to eq('private, no-store')
      expect(data.map { |row| row.dig('candidate', 'full_name') }).to eq(['Ahmed Khan', 'Zahid Ali'])
      expect(data.last).to include(
        'candidate' => { 'id' => candidate.public_id, 'full_name' => 'Zahid Ali',
                         'mobile_number' => candidate.mobile_number, 'cnic' => candidate.cnic },
        'title' => { 'en' => 'Office closed', 'ur' => 'Office closed' },
        'body' => { 'en' => 'Closed Friday', 'ur' => 'جمعہ کو بند' },
        'sent_at' => CandidateNotification.first.created_at.utc.iso8601
      )
    end

    it 'lists only that message’s candidates, a page at a time', :aggregate_failures do
      id = sent_to_two
      send_message(developer, content.merge(candidate_ids: [candidate.public_id]))

      recipients(id, developer, '?page[number]=2&page[size]=1')

      expect(data.map { |row| row.dig('candidate', 'full_name') }).to eq(['Zahid Ali'])
      expect(response.parsed_body.dig('meta', 'pagination'))
        .to include('page' => 2, 'total_count' => 2, 'total_pages' => 2)
    end

    it 'refuses a page that is too large', :aggregate_failures do
      id = sent_to_two

      recipients(id, developer, '?page[size]=51')
      expect(response).to have_http_status(:bad_request)
      recipients(id, developer, '?page[number]=0')
      expect(response).to have_http_status(:bad_request)
    end

    it 'knows no other message' do
      recipients(SecureRandom.uuid)

      expect(response).to have_http_status(:not_found)
    end

    it 'is refused to other staff, a Business Unit Admin included' do
      recipients(sent_to_two, admin)

      expect(response).to have_http_status(:forbidden)
    end

    it 'does not expose another campaign message or its recipients' do
      campaign = create(:campaign, country: assignment.country)
      other_campaign = create(:campaign, country: assignment.country)
      assignment.update!(campaign:)
      developer.update!(selected_campaign: campaign)
      send_message
      announcement_id = data['id']

      developer.update!(selected_campaign: other_campaign)
      recipients(announcement_id)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'sending a message' do
    before { switch_on! }

    it 'adds it to every active candidate’s list and records who sent it' do
      other = create(:candidate_assignment)
      create(:candidate_assignment, candidate: create(:candidate, active: false))

      send_message

      expect(response).to have_http_status(:created)
      expect(data).to include('title_en' => 'Office closed', 'title_ur' => nil, 'recipient_count' => 2,
                              'audience' => { 'country_code' => nil, 'workflow_stage_code' => nil,
                                              'candidate' => nil, 'chosen_candidates' => false })
      expect(CandidateNotification.pluck(:candidate_id)).to contain_exactly(candidate.id, other.candidate_id)
      notification = assignment.candidate_notifications.sole
      expect(notification).to have_attributes(message_code: 'announcement', target: 'none', read_at: nil)
      expect(notification.variables.dig('title', 'ur')).to eq('Office closed')
      audit = AuditEvent.where(action_code: 'app_announcement_sent').sole
      expect(audit.metadata).to include('recipient_count' => 2, 'title' => 'Office closed')
    end

    it 'sends to one chosen candidate, with the Urdu wording' do
      create(:candidate_assignment)

      send_message(developer, content.merge(title_ur: 'دفتر بند', body_ur: 'جمعہ کو بند',
                                            candidate_ids: [candidate.public_id]))

      expect(data.dig('audience', 'candidate', 'id')).to eq(candidate.public_id)
      expect(CandidateNotification.sole.variables.dig('body', 'ur')).to eq('جمعہ کو بند')
    end

    it 'sends to several chosen candidates, and to no one else' do
      other = create(:candidate_assignment)
      create(:candidate_assignment)

      send_message(developer, content.merge(candidate_ids: [candidate.public_id, other.candidate.public_id]))

      expect(CandidateNotification.pluck(:candidate_id)).to contain_exactly(candidate.id, other.candidate_id)
      expect(data['audience']).to include('candidate' => nil, 'chosen_candidates' => true)
    end

    it 'does not allow a hand-picked candidate to cross the selected campaign' do
      campaign = create(:campaign, country: assignment.country)
      other_campaign = create(:campaign, country: assignment.country)
      assignment.update!(campaign:)
      outside = create(:candidate_assignment, country: assignment.country, campaign: other_campaign)
      developer.update!(selected_campaign: campaign)

      send_message(developer, content.merge(candidate_ids: [outside.candidate.public_id]))

      expect(response).to have_http_status(:unprocessable_content)
      expect(CandidateNotification.count).to eq(0)
    end

    it 'treats an empty choice as nobody, never as everyone' do
      send_message(developer, content.merge(candidate_ids: []))

      expect(error_message).to eq('No active candidate matches this choice.')
      expect(CandidateNotification.count).to eq(0)
    end

    it 'refuses more than 100 chosen candidates' do
      send_message(developer, content.merge(candidate_ids: Array.new(101) { SecureRandom.uuid }))

      expect(error_message).to eq('Choose no more than 100 candidates.')
      expect(AppAnnouncement.count).to eq(0)
    end

    it 'gives everyone the English message when only English is written' do
      send_message(developer, content)

      expect(CandidateNotification.all.map(&:variables).uniq).to eq(
        [{ 'title' => { 'en' => 'Office closed', 'ur' => 'Office closed' },
           'body' => { 'en' => content[:body_en], 'ur' => content[:body_en] } }]
      )
    end

    it 'gives everyone the Urdu message when only Urdu is written', :aggregate_failures do
      send_message(developer, { title_ur: 'دفتر بند', body_ur: 'جمعہ کو دفتر بند ہے۔' })

      expect(response).to have_http_status(:created)
      expect(data).to include('title_en' => nil, 'body_en' => nil, 'body_ur' => 'جمعہ کو دفتر بند ہے۔')
      expect(CandidateNotification.first.variables).to eq(
        'title' => { 'en' => 'دفتر بند', 'ur' => 'دفتر بند' },
        'body' => { 'en' => 'جمعہ کو دفتر بند ہے۔', 'ur' => 'جمعہ کو دفتر بند ہے۔' }
      )
      expect(AuditEvent.where(action_code: 'app_announcement_sent').sole.metadata['title']).to eq('دفتر بند')
    end

    it 'gives each candidate their own language when both are written' do
      send_message(developer, { body_en: 'Office closed', body_ur: 'دفتر بند ہے' })

      expect(CandidateNotification.first.variables).to eq(
        'title' => { 'en' => nil, 'ur' => nil }, 'body' => { 'en' => 'Office closed', 'ur' => 'دفتر بند ہے' }
      )
    end

    it 'refuses a title without a message in its language', :aggregate_failures do
      [content.merge(title_ur: 'دفتر بند'), { title_en: 'Office', body_ur: 'دفتر بند ہے' }, { title_ur: 'دفتر' }, {}]
        .each do |wording|
          send_message(developer, wording.merge(country_code: 'qatar'))
          expect(response).to have_http_status(:unprocessable_content)
        end
      expect(AppAnnouncement.count).to eq(0)
    end

    it 'needs no title' do
      send_message(developer, { body_en: 'Our office is closed on Friday.' })

      expect(response).to have_http_status(:created)
      expect(data).to include('title_en' => nil, 'title_ur' => nil)
      expect(CandidateNotification.sole.variables['title']).to eq('en' => nil, 'ur' => nil)
      expect(AuditEvent.where(action_code: 'app_announcement_sent').sole.metadata['title'])
        .to eq('Our office is closed on Friday.')
    end

    it 'narrows by country and stage' do
      create(:candidate_assignment, candidate: create(:candidate, status_code: 'mobilized'))

      send_message(developer, content.merge(country_code: assignment.country.code,
                                            workflow_stage_code: candidate.status_code))

      expect(data['recipient_count']).to eq(1)
      expect(AppAnnouncement.sole.filters)
        .to eq('country_code' => assignment.country.code, 'workflow_stage_code' => candidate.status_code)
    end

    it 'sends once when the same request is repeated' do
      key = SecureRandom.uuid

      2.times { send_message(developer, content, key:) }

      expect(AppAnnouncement.count).to eq(1)
      expect(CandidateNotification.count).to eq(1)
    end

    it 'requires an Idempotency-Key' do
      post '/api/v1/admin/app_announcements', params: { app_announcement: content }.to_json,
                                              headers: headers(developer)

      expect(response).to have_http_status(:bad_request)
      expect(AppAnnouncement.count).to eq(0)
    end

    it 'refuses an empty or too long message' do
      send_message(developer, content.merge(body_en: '  '))
      expect(response).to have_http_status(:unprocessable_content)

      send_message(developer, content.merge(body_en: 'a' * 501))
      expect(response).to have_http_status(:unprocessable_content)
      expect(CandidateNotification.count).to eq(0)
    end

    it 'refuses when nobody matches' do
      send_message(developer, content.merge(candidate_ids: [SecureRandom.uuid]))

      expect(response).to have_http_status(:unprocessable_content)
      expect(error_message).to eq('No active candidate matches this choice.')
      expect(AppAnnouncement.count).to eq(0)
    end

    it 'is refused while notifications are switched off' do
      AppFeatureSetting.current.update!(in_app_notifications_enabled: false)

      send_message

      expect(error_message).to eq('Turn app notifications on before sending a message.')
      expect(CandidateNotification.count).to eq(0)
    end

    it 'is refused to other staff, a Business Unit Admin included' do
      send_message(admin)

      expect(response).to have_http_status(:forbidden)
      expect(AppAnnouncement.count).to eq(0)
    end

    it 'opens to a role once a developer grants it the permission' do
      grant_permission!('business_unit_admin', 'manage_app_notifications')

      send_message(admin)

      expect(response).to have_http_status(:created)
    end
  end

  describe 'POST /api/v1/admin/app_announcement_audiences' do
    def count(audience, user = developer)
      post '/api/v1/admin/app_announcement_audiences', params: { audience: }.to_json, headers: headers(user)
    end

    it 'counts who a message would reach, sending nothing' do
      create(:candidate_assignment)

      count({ country_code: '' })

      expect(data).to eq('recipient_count' => 2)
      expect(CandidateNotification.count).to eq(0)
    end

    it 'counts everyone when nothing is narrowed, but still needs the audience', :aggregate_failures do
      create(:candidate_assignment)

      count({})
      expect(data).to eq('recipient_count' => 2)

      post '/api/v1/admin/app_announcement_audiences', params: {}.to_json, headers: headers(developer)
      expect(response).to have_http_status(:bad_request)
    end

    it 'refuses an unknown country' do
      count({ country_code: 'nowhere' })

      expect(response).to have_http_status(:bad_request)
    end

    it 'is refused to other staff' do
      count({ country_code: '' }, admin)

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'GET /api/v1/admin/app_announcements' do
    def list(params = {}, user = developer)
      get '/api/v1/admin/app_announcements', params:, headers: headers(user).except('Content-Type')
    end

    it 'lists sent messages newest first, a page at a time' do
      switch_on!
      send_message(developer, content.merge(title_en: 'First'))
      send_message(developer, content.merge(title_en: 'Second'))

      list({ page: { size: 1 } })

      expect(data.pluck('title_en')).to eq(['Second'])
      expect(response.parsed_body.dig('meta', 'pagination')).to include('total_count' => 2, 'total_pages' => 2)
      expect(data.first['created_by']).to be_present
    end

    it 'lists only messages sent in the selected campaign' do
      switch_on!
      first_campaign = create(:campaign, country: assignment.country)
      second_campaign = create(:campaign, country: assignment.country)
      assignment.update!(campaign: first_campaign)
      second_assignment = create(:candidate_assignment, country: assignment.country, campaign: second_campaign)

      developer.update!(selected_campaign: first_campaign)
      send_message(developer, content.merge(title_en: 'First campaign'))
      first_announcement = AppAnnouncement.order(:id).last

      developer.update!(selected_campaign: second_campaign)
      send_message(developer, content.merge(title_en: 'Second campaign'))
      list

      expect(data.pluck('title_en')).to eq(['Second campaign'])
      expect(AppAnnouncement.order(:id).last.campaign).to eq(second_campaign)

      developer.update!(selected_campaign: first_campaign)
      list

      expect(data.pluck('title_en')).to eq(['First campaign'])
      expect(first_announcement.campaign).to eq(first_campaign)
      expect(CandidateNotification.pluck(:candidate_id))
        .to contain_exactly(candidate.id, second_assignment.candidate_id)
    end

    it 'refuses an invalid page' do
      %w[0 abc 51].each do |size|
        list({ page: { size: } })

        expect(response).to have_http_status(:bad_request)
      end
    end

    it 'is refused to other staff' do
      list({}, admin)

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'GET /api/v1/admin/app_announcements/:id' do
    before do
      switch_on!
      send_message
    end

    it 'returns one selected-campaign message for the detail page' do
      get "/api/v1/admin/app_announcements/#{data['id']}", headers: headers(developer)

      expect(response).to have_http_status(:ok)
      expect(data).to include('title_en' => 'Office closed', 'recipient_count' => 1)
    end

    it 'does not expose a message outside the selected campaign' do
      message_id = data['id']
      developer.update!(selected_campaign: create(:campaign, country: assignment.country))

      get "/api/v1/admin/app_announcements/#{message_id}", headers: headers(developer)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'GET /api/v1/admin/candidates/:candidate_id/notifications' do
    def list(user = developer, id: candidate.public_id, params: {})
      get "/api/v1/admin/candidates/#{id}/notifications", params:, headers: headers(user).except('Content-Type')
    end

    it 'shows that candidate’s notifications with whether they were read' do
      AppFeatureSetting.current.update!(in_app_notifications_enabled: false)
      CandidateNotifications::Record.call(assignment:, message_code: 'verified', dedupe_key: 'a')
      CandidateNotifications::Record.call(assignment: create(:candidate_assignment), message_code: 'verified',
                                          dedupe_key: 'b')
      assignment.candidate_notifications.sole.mark_read!

      list

      expect(data.sole).to include('message_code' => 'verified', 'read' => true)
      expect(data.sole['read_at']).to be_present
      expect(response.parsed_body['meta']).to include('enabled' => false)
      expect(response.parsed_body.dig('meta', 'pagination')).to include('total_count' => 1)
    end

    it 'is not found for an unknown candidate and refuses a bad page' do
      list(id: SecureRandom.uuid)
      expect(response).to have_http_status(:not_found)

      list(params: { page: { size: 51 } })
      expect(response).to have_http_status(:bad_request)

      list(params: { page: { number: 'x' } })
      expect(response).to have_http_status(:bad_request)
    end

    it 'is refused to other staff, a Business Unit Admin included' do
      list(admin)

      expect(response).to have_http_status(:forbidden)
    end
  end
end
