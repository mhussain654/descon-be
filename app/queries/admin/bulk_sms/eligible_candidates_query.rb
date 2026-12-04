# frozen_string_literal: true

module Admin
  module BulkSms
    # The candidates a developer can send a bulk SMS to, narrowed by any of the
    # candidate list's filters on their own or together: workflow stage
    # (`filter[status]`, optional -- blank means every stage), country, project,
    # craft, registered dates and search, together with whether each was
    # already sent the chosen message.
    #
    # "Sent" means an SMS with that message exists for the candidate's current
    # assignment that went out or is still waiting to (any route: automatic, by
    # hand or bulk). A failed or skipped one does not count, so it can be sent again.
    #
    # `sent` picks who is listed and who the next batch sends to:
    # * 'not_sent' (default) -- never sent this message.
    # * 'sent' -- sent before; the next batch sends it AGAIN to those whose last
    #   one was before `sent_before` (a date, Pakistan time, default today), oldest first.
    # * 'all' -- everyone; the next batch sends to the never-sent and to those last
    #   sent it before `sent_before`.
    # A batch's SMS are dated now, so the people it covers drop out and the next
    # batch goes on with the rest.
    class EligibleCandidatesQuery < ApplicationQuery
      DEFAULT_PAGE_SIZE = 25
      MAX_PAGE_SIZE = 100
      SENT_FILTERS = %w[not_sent sent all].freeze
      COUNTED = "d.candidate_assignment_id = current_assignments.id AND d.message_code = :code
                 AND d.status IN ('pending', 'sent')"
      SENT_SQL = "EXISTS (SELECT 1 FROM candidate_sms_deliveries d WHERE #{COUNTED})".squish.freeze
      NOT_SENT_SQL = "NOT #{SENT_SQL}".freeze
      NOT_SENT_SINCE_SQL = <<~SQL.squish
        NOT EXISTS (SELECT 1 FROM candidate_sms_deliveries d WHERE #{COUNTED} AND d.created_at >= :cutoff)
      SQL
      LAST_SENT_ORDER_SQL = <<~SQL.squish
        (SELECT MAX(d.created_at) FROM candidate_sms_deliveries d
         WHERE d.candidate_assignment_id = current_assignments.id AND d.message_code = ?
           AND d.status IN ('pending', 'sent')) ASC NULLS FIRST
      SQL

      attr_reader :pagination

      def initialize(scope:, params:, message_code:)
        super()
        @scope = scope
        @params = params
        @message_code = message_code
        @pagination = {}
      end

      # One page of candidates for the list, in the order the next batch would take them.
      def call
        paginate(with_assignments(ordered(sent_filtered(base_scope))))
      end

      # Every candidate the list shows, in its order, unpaginated (CSV export).
      def sorted_scope = ordered(sent_filtered(base_scope))

      # {matching:, sent:, remaining:}; `remaining` is who the next batches would send to in the chosen mode.
      def summary
        { matching: base_scope.count, sent: base_scope.where(SENT_SQL, code: @message_code).count,
          remaining: due(base_scope).count }
      end

      # The workflow stage chosen, or nil for every stage.
      def stage_code = status_filter.presence

      # How the batch picks its candidates, recorded on it: the mode and, when sending again, the cutoff date.
      def send_mode
        mode = sent_param
        return { 'sent' => mode } if mode == 'not_sent'

        { 'sent' => mode, 'sent_before' => cutoff.date.iso8601 }
      end

      # The optional narrowing filters in use (country, project, craft codes, dates), for the batch record.
      def narrowing_filters
        raw = @params[:filter]
        filters = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h.except('status').compact_blank : {}
        @params[:search].present? ? filters.merge('search' => @params[:search].to_s) : filters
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

      def due(scope)
        case sent_param
        when 'not_sent' then not_sent(scope)
        when 'sent' then not_sent_since(scope.where(SENT_SQL, code: @message_code))
        else not_sent_since(scope)
        end
      end

      def sent_filtered(scope)
        case sent_param
        when 'not_sent' then not_sent(scope)
        when 'sent' then scope.where(SENT_SQL, code: @message_code)
        else scope
        end
      end

      def not_sent(scope) = scope.where(NOT_SENT_SQL, code: @message_code)

      def not_sent_since(scope)
        scope.where(NOT_SENT_SINCE_SQL, code: @message_code, cutoff: cutoff.time)
      end

      def cutoff = @cutoff ||= Admin::BulkCalls::RecallCutoff.new(@params[:sent_before], field: 'sent_before')

      def status_filter
        raw = @params[:filter]
        raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h['status'].to_s.strip : ''
      end

      def sent_param
        value = @params[:sent].to_s.presence || 'not_sent'
        raise InvalidQueryParameterError.new(field: 'sent') unless SENT_FILTERS.include?(value)

        value
      end

      def with_assignments(scope) = scope.includes(:candidate_assignments)

      def ordered(scope)
        scope.order(Arel.sql(::Candidate.sanitize_sql_array([LAST_SENT_ORDER_SQL, @message_code])),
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
