# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::DocumentDownloads::DocumentTypeCodes do
  before { %w[passport_test ppc_test].each { create(:document_type, code: it) } }

  def codes(raw) = described_class.call(raw, field: 'document_type_codes')

  it 'means every type when nothing is given' do
    expect([nil, '', []].map { codes(it) }).to all(eq([]))
  end

  it 'gives known codes sorted, trimmed and without repeats' do
    expect(codes([' ppc_test', 'PASSPORT_TEST', 'ppc_test', ''])).to eq(%w[passport_test ppc_test])
  end

  it 'refuses an unknown code, or anything but a list of strings', :aggregate_failures do
    [%w[passport_test nope], 'passport_test', [1], { 'a' => 'passport_test' }].each do |raw|
      expect { codes(raw) }.to raise_error(InvalidQueryParameterError) { expect(it.field).to eq('document_type_codes') }
    end
  end
end
