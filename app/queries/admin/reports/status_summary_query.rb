# frozen_string_literal: true

module Admin
  module Reports
    # Status-wise candidate counts across every catalog workflow stage
    # (MPS-804), in catalog display order -- a stage only some countries'
    # processes use still appears, zero-filled -- callers must never need to
    # guess whether a missing key means zero or "not computed". With
    # `stage_codes` (the working campaign's country's stages,
    # Admin::CampaignSelection#stage_codes), only those are zero-filled: any
    # other stage appears only while somebody is at it.
    class StatusSummaryQuery < ApplicationQuery
      def initialize(scope: Candidate.all, stage_codes: nil)
        super()
        @scope = scope
        @stage_codes = stage_codes
      end

      def call
        counts = counts_by_stage_id
        WorkflowStage::CANONICAL_STAGES.filter_map do |stage|
          code = stage.fetch(:code)
          count = counts.fetch(workflow_stage_ids.fetch(code), 0)
          { code:, position: stage.fetch(:position), count: } if count.positive? || listed_stage?(code)
        end
      end

      private

      def listed_stage?(code) = @stage_codes.nil? || @stage_codes.include?(code)

      def counts_by_stage_id
        CurrentAssignmentJoin.call(scope: @scope).group('current_assignments.current_workflow_stage_id').count
      end

      def workflow_stage_ids
        @workflow_stage_ids ||= WorkflowStage.pluck(:code, :id).to_h
      end
    end
  end
end
