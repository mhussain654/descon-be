# frozen_string_literal: true

module Admin
  module DocumentApprovals
    # What the confirm popup of "Approve all candidates" shows: how many will be
    # approved and where each country's candidates go, how many are skipped and
    # why, and the medical appointment form with its defaults (no fields when
    # nobody moves to a medical appointment). `candidate_ids`
    # are sent back on confirm, so exactly the candidates shown are approved,
    # nobody who became ready meanwhile. Changes nothing.
    class PreviewService < ApplicationService
      def initialize(query:)
        @query = query
      end

      def call
        {
          ready_count: @query.count, candidate_count: assessments.size, approvable_count: approvable.size,
          candidate_ids: assessments.map { |assessment| assessment.candidate.public_id },
          moves:, skipped:, form: { fields: approvable.any?(&:books_appointment?) ? Choice.form_fields : [] }
        }
      end

      private

      def assessments
        @assessments ||= begin
          catalog = StageCatalog.new
          @query.page(limit: DocumentApprovalBatch::MAX_CANDIDATES)
                .map { |candidate| Assessment.new(candidate, catalog:) }
        end
      end

      def approvable = @approvable ||= assessments.reject(&:skip_reason)

      def skipped
        assessments.filter_map(&:skip_reason).tally.map { |reason, count| { reason:, count: } }
      end

      # One row per country, stage and whether they move there or already are there; most candidates first.
      def moves
        groups = approvable.group_by { |item| [item.assignment.country, item.stage_code, item.moves?] }
        groups.sort_by { |_, items| -items.size }.map do |(country, stage_code, moves), items|
          { country: reference(country), to_stage: reference(stages.fetch(stage_code)), moves:,
            candidate_count: items.size }
        end
      end

      def reference(record) = { code: record.code, name: record.name_for }

      def stages = @stages ||= WorkflowStage.where(code: approvable.map(&:stage_code).uniq).index_by(&:code)
    end
  end
end
