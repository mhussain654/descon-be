# frozen_string_literal: true

module Admin
  module AppAnnouncements
    # Who an app message would reach: every active candidate with an assignment,
    # optionally narrowed to a country and/or workflow stage, or the candidates
    # picked by hand. An empty pick reaches nobody, never everyone.
    # `scope` carries what the staff member may see (for a group, their campaign).
    class AudienceQuery < ApplicationQuery
      MAX_CHOSEN = 100

      def initialize(scope:, country_code: nil, workflow_stage_code: nil, candidate_ids: nil)
        super()
        @scope = scope
        @country_code = country_code.presence
        @workflow_stage_code = workflow_stage_code.presence
        @candidate_ids = candidate_ids && Array(candidate_ids).compact_blank.uniq
      end

      # [[candidate_id, current_assignment_id], ...]
      def recipients
        @recipients ||= relation.pluck(Arel.sql('candidates.id'), Arel.sql('current_assignments.id'))
      end

      # The narrowing filters in use, for the record of what was sent.
      def filters
        { 'country_code' => @country_code, 'workflow_stage_code' => @workflow_stage_code,
          'chosen_candidates' => (true if chosen? && !single_candidate?) }.compact
      end

      def chosen? = !@candidate_ids.nil?

      def single_candidate? = chosen? && @candidate_ids.one?

      private

      def relation
        narrowed = Admin::Candidates::IndexQuery.new(scope: @scope.where(active: true), params:)
                                                .filtered_scope.except(:includes)
                                                .where.not(current_assignments: { id: nil })
        chosen? ? narrowed.where(public_id: @candidate_ids) : narrowed
      end

      def params
        ActionController::Parameters.new(filter: { country_code: @country_code, status: @workflow_stage_code }.compact)
      end
    end
  end
end
