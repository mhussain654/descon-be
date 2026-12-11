# frozen_string_literal: true

module Admin
  module TeamAccess
    # One staff member's access as the Team access page shows it, from the
    # viewer's side: their level on each module the viewer can use themselves
    # and where it comes from (their tier's default, or a level set for them
    # and by whom), the countries or campaigns they cover, and what the viewer
    # may change.
    class AccessSerializer
      def initialize(user, viewer:)
        @user = user
        @delegation = Access::Delegation.new(viewer)
        @can_update = Admin::TeamAccessPolicy.new(viewer, user).update?
      end

      def as_json(*)
        {
          user: MemberSerializer.new(@user).as_json,
          editable: @can_update,
          scope_kind: scope_kind_json,
          modules: visible_modules.map { |access_module| module_json(access_module) },
          options: options_json
        }
      end

      private

      # The person's own scope kind (null: their tier's), the tier's, and whether
      # the viewer may change it (developers only).
      def scope_kind_json
        { own: @user.scope_kind, tier: @user.staff_role&.scope_kind || 'all',
          editable: scope_kind_editable? }
      end

      # Only the modules the viewer holds some access on: no one is shown a part
      # of the app they cannot use themselves.
      def visible_modules
        AccessModule.active.order(:position).select { |access_module| @delegation.sees_module?(access_module.code) }
      end

      def module_json(access_module)
        personal = personal_levels[access_module.id]
        tier_level = tier_level_for(access_module)
        {
          code: access_module.code, name: access_module.name_for, allowed_levels: access_module.allowed_levels,
          tier_level:, level: personal ? personal.level : tier_level, source: personal ? 'personal' : 'tier',
          set_by: personal && ::Users::ActorReference.call(personal.granted_by),
          set_at: personal && personal.updated_at.utc.iso8601,
          editable: @can_update && @delegation.grants_level_on?(access_module.code)
        }
      end

      def tier_level_for(access_module)
        Access::Level.capped(tier_levels.fetch(access_module.id, Access::Level::NONE),
                             allowed_levels: access_module.allowed_levels)
      end

      # What the viewer may give: the countries or campaigns for this person's
      # scope kind, or both to a viewer who may change the kind, so the page can
      # offer the new kind's choices before saving.
      def options_json
        return { countries: [], campaigns: [] } unless @can_update

        kind = @user.effective_access.scope_kind
        both = scope_kind_editable?
        { countries: both || kind == 'countries' ? country_options : [],
          campaigns: both || kind == 'campaigns' ? campaign_options : [] }
      end

      def scope_kind_editable? = @can_update && @delegation.developer?

      def country_options = @delegation.grantable_countries.order(:name_en).map { |country| CountryJson.call(country) }

      def campaign_options
        @delegation.grantable_campaigns.order(created_at: :desc).map { |campaign| CampaignJson.call(campaign) }
      end

      def personal_levels
        @personal_levels ||= @user.module_levels.includes(:granted_by).index_by(&:access_module_id)
      end

      def tier_levels
        @tier_levels ||= RoleModuleLevel.where(role_id: @user.staff_role&.id).pluck(:access_module_id, :level).to_h
      end
    end
  end
end
