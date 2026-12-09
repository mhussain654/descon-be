# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Access::Level do
  describe '.rank' do
    it 'orders none, read, write, delete, manage' do
      expect(%w[none read write delete manage].map { |level| described_class.rank(level) }).to eq([0, 1, 2, 3, 4])
    end

    it 'treats an unknown level as none' do
      expect(described_class.rank('approve')).to eq(0)
    end
  end

  describe '.capped' do
    it 'keeps a level the module offers' do
      expect(described_class.capped('write', allowed_levels: %w[read write manage])).to eq('write')
    end

    it 'falls to the next lower offered level' do
      expect(described_class.capped('delete', allowed_levels: %w[read write manage])).to eq('write')
    end

    it 'gives none when nothing offered is low enough' do
      expect(described_class.capped('read', allowed_levels: %w[write manage])).to eq('none')
    end

    it 'never goes above the cap' do
      expect(described_class.capped('manage', allowed_levels: %w[read write manage], cap: 'read')).to eq('read')
    end
  end
end
