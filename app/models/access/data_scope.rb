# frozen_string_literal: true

module Access
  # Narrows candidate data to what a staff member covers (ticket 2 of
  # docs/staff-access-control-plan.md):
  # - scope kind `all` (developer, Super User by default): everything;
  # - `countries` (Business Unit Admin): candidates whose current assignment is
  #   in one of their countries;
  # - `campaigns` (Executive): candidates whose current assignment is in one of
  #   their campaigns.
  # A candidate with no assignment yet belongs to no country or campaign, so
  # only staff who see everything see them.
  #
  # Narrows only while the App Settings switch `access_scoping` is on, so it can
  # be switched off without a deploy if someone's countries or campaigns were
  # set wrong. Every filter narrows by `IN (subquery)`, so it composes with the
  # caller's own joins.
  class DataScope
    def initialize(user)
      @user = user
    end

    # True when this person's view is narrowed.
    def narrowed?
      return @narrowed unless @narrowed.nil?

      @narrowed = @user.present? && !access.all_countries? && AppFeatureSetting.enabled?(:access_scoping)
    end

    def candidates(scope)
      narrowed? ? scope.where(id: candidate_ids) : scope
    end

    # Records that name an assignment (payments, documents, communications,
    # AI calls): kept when that assignment's candidate is covered.
    def assignment_records(scope, column: :candidate_assignment_id)
      return scope unless narrowed?

      scope.where(column => ::CandidateAssignment.where(candidate_id: candidate_ids).select(:id))
    end

    # Records that name a candidate (audit events): kept when it is covered,
    # so a record about no candidate is left out.
    def candidate_records(scope, column: :candidate_id)
      narrowed? ? scope.where(column => candidate_ids) : scope
    end

    def campaigns(scope)
      return scope unless narrowed?

      case access.scope_kind
      when 'countries' then scope.where(country_id: access.country_ids)
      when 'campaigns' then scope.where(id: access.campaign_ids)
      else scope.none
      end
    end

    # Records that name a campaign (imports, ZIP downloads): kept when it is
    # covered, or, given an owner column, when this person made them.
    def campaign_records(scope, column: :campaign_id, owner: nil)
      return scope unless narrowed?

      covered = scope.where(column => campaigns(::Campaign.all).select(:id))
      owner ? covered.or(scope.where(owner => @user)) : covered
    end

    # Records only their maker sees once narrowed (bulk SMS and call batches,
    # whose audience was picked from what that person covers).
    def own_records(scope, owner:)
      narrowed? ? scope.where(owner => @user) : scope
    end

    def covers_campaign?(campaign)
      return true unless narrowed?

      campaign.present? && campaigns(::Campaign.where(id: campaign.id)).exists?
    end

    # Whether a new or moved assignment may go in this country and campaign.
    def covers_placement?(country:, campaign:)
      return true unless narrowed?

      case access.scope_kind
      when 'countries' then access.country_ids.include?(country&.id)
      when 'campaigns' then covers_campaign?(campaign)
      else false
      end
    end

    private

    def access = @user.effective_access

    # Candidates whose current (latest) assignment is covered.
    def candidate_ids
      assignments = ::Admin::Reports::CurrentAssignmentJoin.call(scope: ::Candidate.unscoped)
      covered = case access.scope_kind
                when 'countries' then { country_id: access.country_ids }
                when 'campaigns' then { campaign_id: access.campaign_ids }
                else { id: nil }
                end
      assignments.where(current_assignments: covered).select('candidates.id')
    end
  end
end
