# frozen_string_literal: true

require 'rails_helper'

RSpec.describe PushPermissionPromptSetting do
  describe '.effective' do
    it 'serves the default wording, switched on, without writing a row' do
      prompt = described_class.effective.prompt

      expect(prompt[:show]).to be(true)
      expect(prompt.dig(:title, :en)).to eq('Get updates on your phone')
      expect(prompt.dig(:body, :ur)).to be_present
      expect(described_class.count).to eq(0)
    end

    it 'serves what was saved' do
      described_class.current.update!(show_prompt: false, title_en: 'Hear from us')

      expect(described_class.effective.prompt).to include(show: false)
      expect(described_class.effective.title_en).to eq('Hear from us')
    end
  end

  it 'has default wording that passes its own rules' do
    expect(described_class.new(described_class::DEFAULTS)).to be_valid
  end

  it 'trims the wording and requires it in both languages' do
    setting = described_class.new(described_class::DEFAULTS.merge(title_en: '  Updates  ', body_ur: '   '))

    expect(setting).not_to be_valid
    expect(setting.title_en).to eq('Updates')
    expect(setting.errors.attribute_names).to contain_exactly(:body_ur)
  end

  it 'limits the title and body so they fit a phone pop-up' do
    setting = described_class.new(described_class::DEFAULTS.merge(
                                    title_ur: 'a' * (described_class::TITLE_LIMIT + 1),
                                    body_en: 'a' * (described_class::BODY_LIMIT + 1)
                                  ))

    expect(setting).not_to be_valid
    expect(setting.errors.attribute_names).to contain_exactly(:title_ur, :body_en)
  end

  it 'keeps a single row that cannot be destroyed' do
    first = described_class.current

    expect(described_class.current).to eq(first)
    expect { first.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
  end

  it 'reads back the winner when two first saves race' do
    winner = described_class.current
    allow(described_class).to receive_messages(first: nil, first!: winner)
    allow(described_class).to receive(:create!).and_raise(ActiveRecord::RecordNotUnique)

    expect(described_class.current).to eq(winner)
  end
end
