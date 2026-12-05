# frozen_string_literal: true

require 'rails_helper'

RSpec.describe CandidateNotifications::Content do
  def content(message_code, variables = {}, locale: 'en')
    notification = CandidateNotification.new(message_code:, variables:)
    described_class.call(notification:, locale:)
  end

  it 'has a title and both bodies in English and Urdu for every message' do
    locales = %w[en ur]
    (CandidateNotification::MESSAGE_CODES - [CandidateNotification::ANNOUNCEMENT_CODE]).each do |code|
      locales.each do |locale|
        result = content(code, {}, locale:)
        expect(result[:title]).to be_present
        expect(result[:body]).to be_present
      end
    end
  end

  it 'shows a staff-written message exactly as written' do
    # rubocop:disable Style/FormatStringToken -- a typed %{...} must stay as typed
    variables = { 'title' => { 'en' => 'Office closed', 'ur' => 'دفتر بند' },
                  'body' => { 'en' => 'Closed on %{day}.', 'ur' => 'بند ہے۔' } }

    expect(content('announcement', variables)).to eq(title: 'Office closed', body: 'Closed on %{day}.')
    # rubocop:enable Style/FormatStringToken
    expect(content('announcement', variables, locale: 'ur')).to eq(title: 'دفتر بند', body: 'بند ہے۔')
  end

  it 'fills the values in, picking the language of a translated one' do
    variables = { 'document' => { 'en' => 'Passport', 'ur' => 'پاسپورٹ' } }

    expect(content('document_rejected', variables)[:body]).to start_with('Passport was not accepted')
    expect(content('document_rejected', variables, locale: 'ur')[:body]).to start_with('پاسپورٹ')
  end

  it 'uses the wording without details when a value is blank' do
    expect(content('protection_call', { 'date' => '' })[:body]).to eq('Please check your protection appearance.')
    expect(content('qvc_appointment', { 'date' => '04-11-2026' })[:body])
      .to eq('Your QVC appointment is on 04-11-2026.')
  end

  it 'uses the wording a developer saved, filling in its values' do
    # rubocop:disable Style/FormatStringToken -- a typed %{...} placeholder
    CandidateNotificationSetting.row_for('qvc_appointment')
                                .update!(title_en: 'Your QVC day', body_en: 'Come on %{date}.',
                                         plain_body_en: 'Your day is booked.')
    # rubocop:enable Style/FormatStringToken

    expect(content('qvc_appointment', { 'date' => '04-11-2026' }))
      .to eq(title: 'Your QVC day', body: 'Come on 04-11-2026.')
    expect(content('qvc_appointment')[:body]).to eq('Your day is booked.')
    expect(content('qvc_appointment', {}, locale: 'ur')[:body]).to eq('آپ کی QVC اپائنٹمنٹ بک ہو گئی ہے۔')
  end

  it 'opens the screen for the message unless the notification names one' do
    expect(CandidateNotification.new(message_code: 'fee_pending').target).to eq('payment')
    expect(CandidateNotification.new(message_code: 'document_rejected', variables: { 'target' => 'status' }).target)
      .to eq('status')
  end
end
