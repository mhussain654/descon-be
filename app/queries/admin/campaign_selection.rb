# frozen_string_literal: true

module Admin
  # The staff member's working campaign (`users.selected_campaign_id`), applied to
  # every candidate list, dashboard and report:
  # - a campaign picked: only candidates whose current assignment is in it;
  # - all campaigns (nothing picked): every candidate except the Test campaign's.
  #
  # On top of that, always the countries or campaigns the staff member covers
  # (Access::DataScope), so no list, dashboard, report or export shows more.
  #
  # Narrows by `candidates.id IN (subquery)` so it composes with queries that
  # do their own current-assignment join (see Reports::DashboardFilterResolution).
  class CampaignSelection
    attr_reader :campaign

    def initialize(user)
      @campaign = user&.selected_campaign
      @data_scope = Access::DataScope.new(user)
    end

    def all_campaigns? = campaign.nil?

    # The country whose stages lists show, or nil (every stage) under all
    # campaigns or a campaign with no country (the Test campaign).
    def country = campaign&.country

    # The stages of the working campaign's country (MobilizationProcess.for_country),
    # or nil for every stage.
    def stage_codes
      return @stage_codes if defined?(@stage_codes)

      @stage_codes = country && ::MobilizationProcess.stage_codes_for(country)
    end

    def apply(scope)
      selected = if all_campaigns?
                   scope.where.not(id: candidate_ids_in(test_campaign_ids))
                 else
                   scope.where(id: candidate_ids_in(campaign.id))
                 end
      @data_scope.candidates(selected)
    end

    # The same rule for records that belong to an assignment (payments,
    # document submissions, communications, AI calls): kept or dropped by
    # their candidate. Under all campaigns a record without an assignment stays.
    def apply_to_assignment_records(scope, column: :candidate_assignment_id)
      candidate_ids = candidate_ids_in(all_campaigns? ? test_campaign_ids : campaign.id)
      matching = scope.model.where(column => ::CandidateAssignment.where(candidate_id: candidate_ids).select(:id))
      selected = all_campaigns? ? scope.where.not(id: matching.select(:id)) : scope.where(id: matching.select(:id))
      @data_scope.assignment_records(selected, column:)
    end

    # For records that name a candidate campaign directly (imports): the working
    # campaign's, or under all campaigns everything but the Test campaign's.
    # `owner` names the column of who made the record: a staff member whose
    # view is narrowed still sees what they made (see Access::DataScope).
    def apply_to_campaign_records(scope, column: :campaign_id, owner: nil)
      selected = if all_campaigns?
                   scope.where(column => nil).or(scope.where.not(column => test_campaign_ids))
                 else
                   scope.where(column => campaign.id)
                 end
      @data_scope.campaign_records(selected, column:, owner:)
    end

    private

    # Candidates whose current (latest) assignment is in the given campaign(es).
    def candidate_ids_in(campaign_ids)
      Reports::CurrentAssignmentJoin.call(scope: Candidate.unscoped)
                                    .where(current_assignments: { campaign_id: campaign_ids })
                                    .select('candidates.id')
    end

    def test_campaign_ids = Campaign.where(kind: Campaign::TEST_KIND).select(:id)
  end
end
