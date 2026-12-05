# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Candidate notifications', type: :request do
  let(:candidate) { create(:candidate) }
  let(:assignment) { create(:candidate_assignment, candidate:) }

  before { AppFeatureSetting.current.update!(in_app_notifications_enabled: true) }

  def notify(target_assignment, key, message_code: 'verified')
    CandidateNotifications::Record.call(assignment: target_assignment, message_code:, dedupe_key: key)
    CandidateNotification.find_by!(dedupe_key: key)
  end

  def candidate_access_token_for(candidate)
    candidate_session = create(:candidate_session, candidate:)
    CandidateAuthentication::TokenIssuer.call(candidate:, candidate_session:)
  end

  def candidate_auth_headers(candidate, extra_headers = {})
    { 'Authorization' => "Bearer #{candidate_access_token_for(candidate)}" }.merge(extra_headers)
  end

  def unread_count = response.parsed_body.dig('meta', 'unread_count')

  describe 'GET /api/v1/candidate/notifications' do
    it 'lists nothing and says so while notifications are switched off' do
      notify(assignment, 'hidden')
      AppFeatureSetting.current.update!(in_app_notifications_enabled: false)

      get '/api/v1/candidate/notifications', headers: candidate_auth_headers(candidate)

      expect(response.parsed_body['data']).to eq([])
      expect(response.parsed_body['meta'])
        .to include('enabled' => false, 'show_bell' => false, 'show_tab' => false, 'unread_count' => 0)
    end

    it 'says where to show them: the bell, the tab, both or neither' do
      headers = candidate_auth_headers(candidate)
      [[true, false], [false, true], [true, true], [false, false]].each do |bell, tab|
        AppFeatureSetting.current.update!(notification_bell_enabled: bell, notification_tab_enabled: tab)

        get('/api/v1/candidate/notifications', headers:)

        expect(response.parsed_body['meta']).to include('enabled' => true, 'show_bell' => bell, 'show_tab' => tab)
      end
    end

    it 'lists only the candidate’s own, newest first, worded in both languages' do
      older = notify(assignment, 'a')
      older.update!(created_at: 1.day.ago, read_at: Time.current)
      newer = notify(assignment, 'b', message_code: 'fee_pending')
      notify(create(:candidate_assignment), 'someone-else')

      get '/api/v1/candidate/notifications', headers: candidate_auth_headers(candidate)

      expect(response).to have_http_status(:ok)
      expect(response.headers['Cache-Control']).to include('no-store')
      data = response.parsed_body['data']
      expect(data.pluck('id')).to eq([newer.public_id, older.public_id])
      expect(data.first).to include('message_code' => 'fee_pending', 'target' => 'payment', 'read' => false)
      expect(data.first['title']).to include('en' => 'Fee payment due', 'ur' => 'فیس کی ادائیگی باقی ہے')
      expect(data.first['body']['en']).to be_present
      expect(unread_count).to eq(1)
      expect(response.parsed_body.dig('meta', 'enabled')).to be(true)
    end

    it 'carries the wording and switch of the app’s “allow notifications” pop-up' do
      get '/api/v1/candidate/notifications', headers: candidate_auth_headers(candidate)

      prompt = response.parsed_body.dig('meta', 'push_prompt')
      expect(prompt).to include('show' => true)
      expect(prompt['title']).to include('en' => 'Get updates on your phone', 'ur' => 'اپنے فون پر اطلاع پائیں')
      expect(prompt['body']['en']).to start_with('Allow notifications')
      expect(prompt['body']['ur']).to be_present
    end

    it 'sends the pop-up as developers last saved it' do
      PushPermissionPromptSetting.current.update!(show_prompt: false, title_en: 'Hear from us')

      get '/api/v1/candidate/notifications', headers: candidate_auth_headers(candidate)

      prompt = response.parsed_body.dig('meta', 'push_prompt')
      expect(prompt).to include('show' => false)
      expect(prompt.dig('title', 'en')).to eq('Hear from us')
    end

    it 'leaves out a notification that was only pushed' do
      notify(assignment, 'listed-1')
      notify(assignment, 'push-only').update!(listed: false)

      get '/api/v1/candidate/notifications', headers: candidate_auth_headers(candidate)

      expect(response.parsed_body['data'].size).to eq(1)
      expect(unread_count).to eq(1)
    end

    it 'pages the list' do
      3.times { |n| notify(assignment, "page-#{n}") }

      get '/api/v1/candidate/notifications', params: { page: { number: 2, size: 2 } },
                                             headers: candidate_auth_headers(candidate)

      expect(response.parsed_body['data'].size).to eq(1)
      expect(response.parsed_body.dig('meta', 'pagination'))
        .to include('page' => 2, 'total_count' => 3, 'total_pages' => 2)
    end

    it 'refuses an oversized or invalid page' do
      %w[51 abc 0].each do |size|
        get '/api/v1/candidate/notifications', params: { page: { size: } }, headers: candidate_auth_headers(candidate)

        expect(response).to have_http_status(:bad_request)
      end
    end

    it 'requires a signed-in candidate who has given consent' do
      get '/api/v1/candidate/notifications'
      expect(response).to have_http_status(:unauthorized)

      unconsented = create(:candidate, skip_consent: true)
      get '/api/v1/candidate/notifications', headers: candidate_auth_headers(unconsented)
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'marking as read' do
    it 'marks one notification and returns what is left unread' do
      first = notify(assignment, 'a')
      notify(assignment, 'b')

      post "/api/v1/candidate/notifications/#{first.public_id}/read", headers: candidate_auth_headers(candidate)

      expect(response).to have_http_status(:ok)
      expect(first.reload).to be_read
      expect(response.parsed_body.dig('data', 'unread_count')).to eq(1)

      read_at = first.read_at
      post "/api/v1/candidate/notifications/#{first.public_id}/read", headers: candidate_auth_headers(candidate)
      expect(first.reload.read_at).to eq(read_at)
    end

    it 'does not find another candidate’s notification' do
      other = notify(create(:candidate_assignment), 'other')

      post "/api/v1/candidate/notifications/#{other.public_id}/read",
           headers: candidate_auth_headers(assignment.candidate)

      expect(response).to have_http_status(:not_found)
      expect(other.reload).not_to be_read
    end

    it 'marks all of the candidate’s own as read' do
      mine = [notify(assignment, 'a'), notify(assignment, 'b')]
      other = notify(create(:candidate_assignment), 'other')

      post '/api/v1/candidate/notification_reads', headers: candidate_auth_headers(candidate)

      expect(response.parsed_body.dig('data', 'unread_count')).to eq(0)
      expect(mine.map(&:reload)).to all(be_read)
      expect(other.reload).not_to be_read
    end
  end
end
