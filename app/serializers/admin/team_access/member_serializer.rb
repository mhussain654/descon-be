# frozen_string_literal: true

module Admin
  module TeamAccess
    # One row of the Team access list: the staff account, how their data is
    # limited, and the countries or campaigns they cover. Expects
    # country_scopes: :country and campaign_scopes: :campaign preloaded.
    class MemberSerializer
      def initialize(user)
        @user = user
      end

      def as_json(*)
        ::Users::SummarySerializer.new(@user).as_json.merge(
          scope_kind: @user.scope_kind || @user.staff_role&.scope_kind || 'all',
          countries: @user.country_scopes.map { |scope| CountryJson.call(scope.country) },
          campaigns: @user.campaign_scopes.map { |scope| CampaignJson.call(scope.campaign) }
        )
      end
    end

    module CountryJson
      def self.call(country) = { code: country.code, name: country.name_for }
    end

    module CampaignJson
      def self.call(campaign) = { id: campaign.public_id, code: campaign.code, name: campaign.name }
    end
  end
end
