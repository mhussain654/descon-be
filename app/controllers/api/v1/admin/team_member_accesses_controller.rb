# frozen_string_literal: true

module Api
  module V1
    module Admin
      # One team member's access on the Team access page: their level on each
      # module and the countries or campaigns they cover. Changes go through
      # Access::GrantService, which applies the delegation rules and audits them.
      class TeamMemberAccessesController < ProtectedStaffController
        def show
          authorize member, :show?, policy_class: ::Admin::TeamAccessPolicy
          render_success(data: serialized(member))
        end

        # `levels`: { module_code => level }, null putting a module back to the
        # tier's default. `country_codes` / `campaign_ids`: the full set wanted
        # from those the signed-in staff member may give. `scope_kind` (developers
        # only): all, countries, campaigns, or null for the tier's kind.
        def update
          authorize member, :update?, policy_class: ::Admin::TeamAccessPolicy

          updated = ::Access::GrantService.call(actor: current_user, user: member, request_id: request.request_id,
                                                changes: grant_params)
          render_success(data: serialized(updated))
        end

        private

        def member
          @member ||= policy_scope(::User, policy_scope_class: ::Admin::TeamAccessPolicy::Scope)
                      .find_by!(public_id: params.expect(:team_member_id))
        end

        def grant_params
          access = params.require(:access)
          changes = {
            levels: levels_param(access),
            country_codes: list_param(access, :country_codes),
            campaign_ids: list_param(access, :campaign_ids)
          }
          access.key?(:scope_kind) ? changes.merge(scope_kind: scope_kind_param(access)) : changes
        end

        def scope_kind_param(access)
          value = access[:scope_kind]
          raise ValidationError.new(field: 'access.scope_kind') unless value.nil? || value.is_a?(String)

          value
        end

        def levels_param(access)
          levels = access[:levels]
          return {} if levels.nil?
          raise ValidationError.new(field: 'access.levels') unless levels.is_a?(ActionController::Parameters)

          levels.to_unsafe_h.each do |code, level|
            raise ValidationError.new(field: "access.levels.#{code}") unless level.nil? || level.is_a?(String)
          end
        end

        def list_param(access, key)
          return nil unless access.key?(key)

          values = access[key]
          valid = values.is_a?(Array) && values.all?(String)
          raise ValidationError.new(field: "access.#{key}") unless valid || values.nil? || values == ''

          Array(values.presence)
        end

        def serialized(user) = ::Admin::TeamAccess::AccessSerializer.new(user, viewer: current_user).as_json
      end
    end
  end
end
