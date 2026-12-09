# frozen_string_literal: true

FactoryBot.define do
  factory :access_module do
    sequence(:code) { |n| "test_module_#{n}" }
    sequence(:position) { |n| 1000 + n }
    allowed_levels { Access::Level::GRANTABLE }
    active { true }
    system_defined { false }
  end

  factory :role_module_level do
    role
    access_module
    level { 'read' }
  end

  factory :user_module_level do
    user
    access_module
    level { 'write' }
    granted_by { nil }
  end

  factory :user_country_scope do
    user
    country
    granted_by { nil }
  end

  factory :user_campaign_scope do
    user
    campaign
    granted_by { nil }
  end
end
