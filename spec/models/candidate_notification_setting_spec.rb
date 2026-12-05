# frozen_string_literal: true

# rubocop:disable Style/FormatStringToken -- the %{...} placeholders as staff type them
require 'rails_helper'

RSpec.describe CandidateNotificationSetting do
  let(:catalog) { CandidateNotifications::Catalog }

  it 'covers every automatic notification, each with wording, a screen and an admin label', :aggregate_failures do
    expect(catalog::CODES).to match_array(CandidateNotification::MESSAGE_CODES - ['announcement'])
    expect(catalog::DEFAULT_ON - catalog::CODES).to be_empty
    catalog::CODES.product(%w[en ur]).each do |code, locale|
      parts = described_class.placeholders(code).any? ? %w[title body plain_body] : %w[title body]
      missing = parts.reject { |part| described_class.built_in(code, part, locale).present? }
      expect(missing).to be_empty, "#{code} (#{locale}) lacks #{missing.join(', ')}"
      expect(I18n.t("candidate_notification_settings.events.#{code}", locale:, raise: true)).to be_present
    end
    catalog::GROUPS.keys.product(%i[en ur]).each do |group, locale|
      expect(I18n.t("candidate_notification_settings.groups.#{group}", locale:, raise: true)).to be_present
    end
  end

  it 'switches on only the few that are on by default, without writing a row' do
    expect(described_class.for('fee_pending')).to have_attributes(in_app_enabled: true, push_enabled: true)
    expect(described_class.for('registered')).to have_attributes(in_app_enabled: false, push_enabled: false)
    expect(described_class.count).to eq(0)
  end

  it 'keeps only wording that differs from the built-in one' do
    setting = described_class.row_for('fee_pending')

    setting.update!(title_en: '  Fee payment due  ', body_en: 'Pay your fee today.', title_ur: ' ')

    expect(setting).to have_attributes(title_en: nil, title_ur: nil, body_en: 'Pay your fee today.')
    expect(setting.wording('title', 'en')).to eq('Fee payment due')
    expect(setting).to be_reworded
  end

  it 'refuses a value the notification does not have, and any value where none can be filled in' do
    setting = described_class.row_for('qvc_appointment')
    setting.assign_attributes(title_en: 'On %{date}', body_en: 'On %{day}', body_ur: '%{date}',
                              plain_body_en: '%{date}')

    expect(setting).not_to be_valid
    expect(setting.errors.attribute_names).to contain_exactly(:title_en, :body_en, :plain_body_en)
  end

  it 'limits the title and message so they fit a phone' do
    setting = described_class.row_for('verified')
    setting.assign_attributes(title_ur: 'a' * 81, body_en: 'a' * 301)

    expect(setting).not_to be_valid
    expect(setting.errors.attribute_names).to contain_exactly(:title_ur, :body_en)
  end

  it 'reads back the winner when two first saves race' do
    winner = described_class.row_for('verified')
    allow(described_class).to receive_messages(find_by: nil, find_by!: winner)
    allow(described_class).to receive(:with_defaults).and_raise(ActiveRecord::RecordNotUnique)

    expect(described_class.row_for('verified')).to eq(winner)
  end
end
# rubocop:enable Style/FormatStringToken
