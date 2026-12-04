# frozen_string_literal: true

module Admin
  module BulkCalls
    # The candidates an admin can bulk-call, narrowed by any of the candidate
    # list's filters on their own or together: workflow stage (`filter[status]`,
    # optional -- blank means every stage), country, project, craft, registered
    # dates and search, together with whether each has already been called with
    # the chosen voice.
    #
    # "Called" means a call with that voice already exists for the candidate's
    # current assignment (from a bulk batch or an automatic stage call), or one
    # is still queued in a bulk batch.
    #
    # `called` picks who is listed and who the next batch calls:
    # * 'not_called' (default) -- never called with this voice.
    # * 'called' -- called before; the next batch calls them AGAIN, those whose
    #   last call with this voice was before `called_before` (a date, Pakistan
    #   time, default today), oldest call first.
    # * 'all' -- everyone; the next batch calls the never-called and those last
    #   called before `called_before`.
    # Each batch's calls are dated now, so the people it called drop out and the
    # next batch goes on with the rest: nobody is called twice in one round.
    class EligibleCandidatesQuery < ApplicationQuery
      DEFAULT_PAGE_SIZE = 25
      MAX_PAGE_SIZE = 100
      CALLED_FILTERS = %w[not_called called all].freeze
      include CallHistorySql

      attr_reader :pagination

      def initialize(scope:, params:, voice:)
        super()
        @scope = scope
        @params = params
        @voice = voice
        @pagination = {}
      end

      # One page of candidates for the list, in the order the next batch would take them.
      def call
        paginate(with_assignments(ordered(called_filtered(base_scope))))
      end

      # Every candidate the list shows, in its order, unpaginated (CSV export).
      def sorted_scope = ordered(called_filtered(base_scope))

      # {matching:, called:, remaining:} for the chosen filters; `remaining` is who the
      # next batches would call in the chosen mode (still to call, or to call again).
      def summary
        called = base_scope.where(CALLED_SQL, voice: @voice.voice_id).count
        { matching: base_scope.count, called:, remaining: due(base_scope).count }
      end

      # The workflow stage chosen, or nil for every stage.
      def stage_code = status_filter.presence

      # How the batch picks its candidates, recorded on it: the mode and, when re-calling, the cutoff date.
      def call_mode
        mode = called_param
        return { 'called' => mode } if mode == 'not_called'

        { 'called' => mode, 'called_before' => recall_cutoff.date.iso8601 }
      end

      # The optional narrowing filters in use (country, project, craft codes), for the batch record.
      def narrowing_filters
        raw = @params[:filter]
        raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h.except('status').compact_blank : {}
      end

      # The first `limit` candidates due in the chosen mode, in a stable order. Used to start a batch.
      def next_candidates(limit)
        with_assignments(ordered(due(base_scope))).limit(limit)
      end

      private

      def base_scope
        @base_scope ||= Admin::Candidates::IndexQuery.new(scope: @scope.where(active: true), params: @params)
                                                     .filtered_scope.except(:includes)
      end

      # Who a batch calls next: the never-called, those to call again, or both.
      def due(scope)
        case called_param
        when 'not_called' then not_called(scope)
        when 'called' then not_called_since(scope.where(CALLED_SQL, voice: @voice.voice_id))
        else not_called_since(scope)
        end
      end

      def not_called_since(scope)
        scope.where(NOT_CALLED_SINCE_SQL, voice: @voice.voice_id, cutoff: recall_cutoff.time)
      end

      def recall_cutoff = @recall_cutoff ||= RecallCutoff.new(@params[:called_before])

      def status_filter
        raw = @params[:filter]
        raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h['status'].to_s.strip : ''
      end

      def called_filtered(scope)
        case called_param
        when 'not_called' then not_called(scope)
        when 'called' then scope.where(CALLED_SQL, voice: @voice.voice_id)
        else scope
        end
      end

      def not_called(scope) = scope.where(NOT_CALLED_SQL, voice: @voice.voice_id)

      def called_param
        value = @params[:called].to_s.presence || 'not_called'
        raise InvalidQueryParameterError.new(field: 'called') unless CALLED_FILTERS.include?(value)

        value
      end

      # Only the assignments are needed (for the reference number and the current assignment), not the
      # country/project/craft/stage the candidate list preloads.
      def with_assignments(scope) = scope.includes(:candidate_assignments)

      def ordered(scope)
        scope.order(Arel.sql(::Candidate.sanitize_sql_array([LAST_CALL_ORDER_SQL, @voice.voice_id])),
                    'current_assignments.updated_at ASC', 'candidates.id ASC')
      end

      def paginate(scope)
        number = positive_integer(@params.dig(:page, :number), 'page.number', default: 1)
        size = positive_integer(@params.dig(:page, :size), 'page.size', default: DEFAULT_PAGE_SIZE)
        raise InvalidQueryParameterError.new(field: 'page.size') if size > MAX_PAGE_SIZE

        total_count = scope.count
        @pagination = { page: number, per_page: size, total_count:, total_pages: (total_count.to_f / size).ceil }
        scope.offset((number - 1) * size).limit(size)
      end

      def positive_integer(value, field, default:)
        return default if value.blank?

        result = Integer(value, exception: false)
        raise InvalidQueryParameterError.new(field:) unless result&.positive?

        result
      end
    end
  end
end
