# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Access::PermissionMap do
  let(:modules) { AccessModule::SYSTEM_MODULES.index_by { |definition| definition.fetch(:code) } }

  it 'maps every system permission code' do
    expect(described_class.codes).to match_array(Permission::SYSTEM_PERMISSIONS.map { |p| p.fetch(:code) })
  end

  it 'maps each code to a system module at a level that module offers' do
    described_class::LEVEL_BY_CODE.each do |code, (module_code, level)|
      expect(modules).to have_key(module_code), "#{code} names unknown module #{module_code}"
      expect(modules.fetch(module_code).fetch(:allowed_levels)).to include(level), "#{code} asks for #{level}"
    end
  end

  it 'answers the module and level for a code, by string or symbol' do
    expect(described_class.module_level_for('manage_payments')).to eq(%w[payments write])
    expect(described_class.module_level_for(:view_candidates)).to eq(%w[candidates read])
  end

  it 'answers nothing for a code it does not know' do
    expect(described_class.module_level_for('fly_to_the_moon')).to be_nil
  end

  it 'keeps the technical switches with developer tools, which no tier starts with' do
    %w[manage_app_settings manage_ai_call_settings manage_ai_call_scripts access_communications_menu
       send_candidate_otp].each do |code|
      expect(described_class.module_level_for(code)).to eq(%w[developer_tools manage])
    end
    expect(modules.fetch('developer_tools').fetch(:defaults)).to be_empty
  end
end
