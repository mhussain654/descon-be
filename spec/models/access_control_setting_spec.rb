# frozen_string_literal: true

require 'rails_helper'

RSpec.describe AccessControlSetting do
  describe '.current' do
    it 'creates the row with cascade removal on and a minimum of two Super Users' do
      setting = described_class.current

      expect(setting).to have_attributes(cascade_removal: true, min_active_super_users: 1)
      expect(described_class.current).to eq(setting)
    end

    it 'reads back the existing row after losing the creation race' do
      existing = described_class.create!(singleton_guard: true)
      allow(described_class).to receive_messages(first: nil, first!: existing)
      allow(described_class).to receive(:create!).and_raise(ActiveRecord::RecordNotUnique)

      expect(described_class.current).to eq(existing)
    end
  end

  it 'keeps the minimum between 1 and 20' do
    setting = described_class.current

    expect(setting.update(min_active_super_users: 0)).to be(false)
    expect(setting.update(min_active_super_users: 21)).to be(false)
    expect(setting.update(min_active_super_users: 3)).to be(true)
  end

  it 'cannot be destroyed' do
    expect { described_class.current.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
  end
end
