# frozen_string_literal: true

module Api
  module V1
    module Admin
      # The Team access list: the staff accounts below the signed-in staff
      # member that they manage (Access::Delegation), with the countries or
      # campaigns each covers. Paginated, filtered and sorted like GET /users.
      class TeamMembersController < ProtectedStaffController
        def index
          authorize :team_access, :index?, policy_class: ::Admin::TeamAccessPolicy

          team = policy_scope(::User, policy_scope_class: ::Admin::TeamAccessPolicy::Scope)
                 .includes(country_scopes: :country, campaign_scopes: :campaign)
          query = ::Users::IndexQuery.new(scope: team, params:)
          members = query.call.map { |user| ::Admin::TeamAccess::MemberSerializer.new(user).as_json }

          render_payload(collection_payload(data: members, pagination: query.pagination))
        end
      end
    end
  end
end
