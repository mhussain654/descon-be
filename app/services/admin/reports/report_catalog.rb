# frozen_string_literal: true

module Admin
  module Reports
    # Single place mapping a report's URL key to the query object that
    # produces it (MPS-804/MPS-806) -- the reports controller and its
    # export action both go through this instead of each hardcoding the
    # list of valid report types.
    class ReportCatalog
      # Each report is narrowed by the dashboards' own filters (country,
      # project, craft and registered date range, see DashboardFilterResolution),
      # so a report can cover one import batch. The status summary lists only
      # the working campaign's country's stages (CampaignSelection#stage_codes).
      HANDLERS = {
        'status_summary' => lambda { |scope:, campaign_selection:, **|
          StatusSummaryQuery.call(scope:, stage_codes: campaign_selection&.stage_codes)
        },
        'mobilization' => ->(scope:, **) { MobilizationQuery.call(scope:) },
        'craft_summary' => ->(scope:, **) { CraftSummaryQuery.call(scope:) },
        'outcome_tracking' => ->(scope:, **) { OutcomeTrackingQuery.call(scope:) },
        'conversion' => ->(scope:, **) { ConversionQuery.call(scope:) },
        'trend' => lambda { |params:, scope:, **|
          TrendQuery.call(scope:, granularity: params[:granularity].presence || 'monthly')
        }
      }.freeze
      REPORT_TYPES = HANDLERS.keys.freeze

      def self.data_for(report_type, params: {}, campaign_selection: nil)
        handler = HANDLERS[report_type]
        raise InvalidQueryParameterError.new(field: 'report_type') if handler.blank?

        handler.call(params:, scope: DashboardFilterResolution.call(params:, campaign_selection:), campaign_selection:)
      end
    end
  end
end
