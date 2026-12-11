# frozen_string_literal: true

module Admin
  module Dashboards
    # Assembles the MPS dashboard (MPS-802): pipeline/status queues,
    # delayed/critical case counts, craft and mobilization (Qatar-BU)
    # summaries, the mobilization trend, the conversion funnel (reused
    # unchanged from the Admin dashboard -- same query, same real data), and
    # the single most recently mobilized candidate.
    class MpsSummaryService < ApplicationService
      def initialize(trend_granularity: 'monthly', params: ActionController::Parameters.new, campaign_selection: nil)
        @trend_granularity = trend_granularity
        @params = params
        @campaign_selection = campaign_selection
      end

      def call
        scope = filtered_scope
        summary(scope).merge(delay_summary(scope))
      end

      private

      def summary(scope)
        {
          workflow_stage_queue: Reports::StatusSummaryQuery.call(scope:, stage_codes: @campaign_selection&.stage_codes),
          craft_summary: Reports::CraftSummaryQuery.call(scope:),
          mobilization: Reports::MobilizationQuery.call(scope:),
          mobilization_trend: Reports::TrendQuery.call(scope:, granularity: @trend_granularity),
          conversion_funnel: Reports::ConversionQuery.call(scope:),
          latest_mobilization: Reports::LatestMobilizationQuery.call(scope:)
        }
      end

      def delay_summary(scope)
        delays = Reports::DelayedCasesQuery.new(scope:)
        { delayed_cases: delays.call, attention_candidates: delays.attention_candidates }
      end

      def filtered_scope
        Reports::DashboardFilterResolution.call(params: @params, campaign_selection: @campaign_selection)
      end
    end
  end
end
