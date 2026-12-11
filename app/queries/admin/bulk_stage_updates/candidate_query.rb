# frozen_string_literal: true

module Admin
  module BulkStageUpdates
    # The candidates on the Bulk stage update page: active candidates at one
    # stage (`stage_code`), optionally of one craft and matching a name/CNIC
    # search (Admin::Candidates::IndexQuery's own filters), whose next stage in
    # their own process is one the page moves candidates into (Stages).
    #
    # The next stage depends on the process (KSA, Qatar, standard), so
    # #next_stage_counts groups them by it and #scope keeps one next stage
    # (`to_stage_code`). A candidate held by an outcome (visa not issued,
    # medically unfit) or, for Mobilized, whose flight has not left yet is
    # `held`: listed after the rest, with the reason, and not moved. Holds are
    # worked out in SQL so the list can sort and count them; the move itself
    # still checks every rule.
    class CandidateQuery
      HOLD_SQL = <<~SQL.squish
        CASE
          WHEN current_process_stages.action_type = 'visa_decision' AND COALESCE((
            SELECT decisions.outcome_code FROM candidate_visa_decisions decisions
            WHERE decisions.candidate_assignment_id = current_assignments.id
            ORDER BY decisions.created_at DESC, decisions.id DESC LIMIT 1
          ), '') <> 'issued' THEN 'visa_issued_required'
          WHEN current_process_stages.action_type = 'medical_outcome' AND COALESCE((
            SELECT results.outcome_code FROM candidate_medical_results results
            WHERE results.candidate_assignment_id = current_assignments.id
            ORDER BY results.created_at DESC, results.id DESC LIMIT 1
          ), '') NOT IN ('fit', 'not_required') THEN 'medical_fit_required'
          WHEN next_process_stages.action_type = 'mobilization' AND NOT EXISTS (
            SELECT 1 FROM candidate_flight_details flights
            WHERE flights.candidate_assignment_id = current_assignments.id
              AND (flights.flight_departure_at AT TIME ZONE 'UTC' AT TIME ZONE 'Asia/Karachi')::date <= :today
          ) THEN 'flight_not_departed'
        END
      SQL

      HELD_SQL = "(#{HOLD_SQL}) IS NOT NULL".freeze
      # Movable first, then by name.
      ORDER_SQL = "#{HELD_SQL}, candidates.full_name ASC, candidates.public_id ASC".freeze
      HOLD_REASON_SELECT_SQL = "(#{HOLD_SQL}) AS hold_reason".freeze

      NEXT_STAGE_JOIN_SQL = <<~SQL.squish
        INNER JOIN mobilization_process_stages current_process_stages
          ON current_process_stages.id = current_assignments.current_mobilization_process_stage_id
        INNER JOIN mobilization_process_stages next_process_stages
          ON next_process_stages.mobilization_process_id = current_assignments.mobilization_process_id
         AND next_process_stages.position = (
           SELECT MIN(later.position) FROM mobilization_process_stages later
           WHERE later.mobilization_process_id = current_assignments.mobilization_process_id
             AND later.position > current_process_stages.position
         )
        INNER JOIN workflow_stages next_workflow_stages ON next_workflow_stages.id = next_process_stages.workflow_stage_id
      SQL

      def initialize(scope:, stage_code:, to_stage_code: nil, craft_code: nil, search: nil)
        @base_scope = scope
        @stage_code = stage_code.to_s.strip.downcase
        @to_stage_code = to_stage_code.to_s.strip.downcase.presence
        @craft_code = craft_code.to_s.strip.presence
        @search = search.to_s.strip.presence
      end

      # Candidates at the stage per next stage: { stage code => count }.
      def next_stage_counts
        at_stage.group('next_workflow_stages.code').count
      end

      # Candidates moving into `to_stage_code`, movable ones first, then by name.
      def scope
        @scope ||= at_stage.where(next_workflow_stages: { code: @to_stage_code })
                           .reorder(bound(ORDER_SQL))
      end

      def held_count = scope.unscope(:order).where(HELD_SQL, today:).count

      # One page of #scope with each candidate's `hold_reason` (nil when they can
      # move); with `public_ids`, only those candidates. `preload` names what to
      # load with each current assignment.
      def page(offset:, limit:, public_ids: nil, preload: %i[craft current_workflow_stage])
        rows = public_ids.nil? ? scope : scope.where(public_id: public_ids)
        rows.unscope(:includes)
            .includes(candidate_assignments: preload)
            .select('candidates.*', bound(HOLD_REASON_SELECT_SQL))
            .offset(offset).limit(limit).to_a
      end

      private

      def at_stage
        @at_stage ||= index_query.filtered_scope
                                 .where(active: true)
                                 .joins(NEXT_STAGE_JOIN_SQL)
                                 .where(next_process_stages: { action_type: Stages::ACTION_TYPES })
      end

      def index_query
        ::Admin::Candidates::IndexQuery.new(
          scope: @base_scope,
          params: ActionController::Parameters.new(search: @search,
                                                   filter: { status: @stage_code, craft_code: @craft_code }.compact)
        )
      end

      def today = @today ||= CandidateFlightDetail.pakistan_today

      # The constant SQL with today's date bound in.
      def bound(sql) = Arel.sql(ActiveRecord::Base.sanitize_sql_array([sql, { today: }]))
    end
  end
end
