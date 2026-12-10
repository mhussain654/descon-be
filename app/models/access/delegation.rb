# frozen_string_literal: true

module Access
  # What one staff member may hand down on the Team access page (the
  # delegation rules in docs/staff-access-control-plan.md):
  # - they change only people ranked below them, never themselves;
  # - they see only the modules they hold some access on, and set a module's
  #   level only where they hold manage on it;
  # - they give countries and campaigns only inside their own scope;
  # - a staff member who covers only some countries or campaigns sees, among
  #   the people below them, those who share part of their scope or have none
  #   yet (so a new Executive can be given campaigns).
  # Developers may change anyone but themselves and other developers, and
  # may set any level and any country or campaign.
  class Delegation
    def initialize(actor)
      @actor = actor
    end

    def developer? = @actor.role == Role::DEVELOPER

    # The staff accounts this person manages, from the given User scope.
    def team(scope = User.all)
      below = scope.where(role: team_role_codes).where.not(id: @actor.id)
      access.all_countries? ? below : below.where(id: sharing_user_ids)
    end

    def manages?(user) = user.present? && team.exists?(id: user.id)

    def grants_level_on?(module_code) = developer? || access.at_least?(module_code, Level::MANAGE)

    # A module the person has no access to is hidden from them, not just locked.
    def sees_module?(module_code) = developer? || access.level(module_code) != Level::NONE

    # Countries this person may give or take away.
    def grantable_countries
      return Country.active if access.all_countries?

      Country.where(id: access.country_ids)
    end

    # Regular campaigns this person may give or take away.
    def grantable_campaigns
      campaigns = Campaign.active.where(kind: 'regular')
      case access.scope_kind
      when 'all' then campaigns
      when 'countries' then campaigns.where(country_id: access.country_ids)
      else campaigns.where(id: access.campaign_ids)
      end
    end

    private

    def access = @access ||= @actor.effective_access

    def team_role_codes
      roles = Role.where(active: true).where.not(code: Role::DEVELOPER)
      roles = roles.where(rank: ...@actor.role_level) unless developer?
      roles.select(:code)
    end

    # People who share part of this person's scope, or who have none yet.
    def sharing_user_ids
      unscoped = User.where.missing(:country_scopes).where.missing(:campaign_scopes).select(:id)
      User.where(id: shared_country_user_ids).or(User.where(id: shared_campaign_user_ids))
          .or(User.where(id: unscoped)).select(:id)
    end

    def shared_country_user_ids = UserCountryScope.where(country_id: grantable_countries.select(:id)).select(:user_id)

    def shared_campaign_user_ids
      UserCampaignScope.where(campaign_id: grantable_campaigns.select(:id)).select(:user_id)
    end
  end
end
