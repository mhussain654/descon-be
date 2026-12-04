# frozen_string_literal: true

module Admin
  module AuthenticationLogs
    # The Candidates tab's filters, applied to CandidateIndexQuery's joined scope.
    #
    # `filter[activity]`:
    #   signed_in       - signed in to the app right now (an active account with a live session)
    #   signed_out      - has signed in before, but is not signed in now: they signed out, their
    #                     session expired or was ended, or the account was deactivated
    #   never_signed_in - has never signed in
    #
    # `filter[last_seen_from]` / `filter[last_seen_to]` (YYYY-MM-DD) bound the day the candidate
    # last used the app, as calendar days in Pakistan time; either end may be left open.
    class CandidateFilters
      ACTIVITIES = %w[signed_in signed_out never_signed_in].freeze
      DATE_FILTERS = %w[last_seen_from last_seen_to].freeze
      ALLOWED = ['activity', *DATE_FILTERS].freeze
      TIME_ZONE = 'Asia/Karachi'
      NEVER_SIGNED_IN = { session_stats: { candidate_id: nil } }.freeze

      attr_reader :applied

      def initialize(raw)
        @values = permitted(raw)
        @applied = {}
      end

      def apply(scope)
        by_last_seen(by_activity(scope))
      end

      private

      def permitted(raw)
        return {} unless raw.respond_to?(:to_unsafe_h)

        raw.to_unsafe_h.compact_blank.tap do |values|
          invalid = values.keys - ALLOWED
          raise UnsupportedFilterError.new(filter_name: invalid.first) if invalid.any?
        end
      end

      def by_activity(scope)
        activity = @values['activity']
        return scope if activity.blank?

        raise InvalidQueryParameterError.new(field: 'filter.activity') unless ACTIVITIES.include?(activity)

        @applied[:activity] = activity
        send(activity, scope)
      end

      def signed_in(scope) = scope.where(id: signed_in_ids)

      def signed_out(scope) = scope.where.not(NEVER_SIGNED_IN).where.not(id: signed_in_ids)

      def never_signed_in(scope) = scope.where(NEVER_SIGNED_IN)

      def signed_in_ids
        ::Candidate.where(active: true, id: ::CandidateSession.signed_in.select(:candidate_id)).select(:id)
      end

      def by_last_seen(scope)
        days = chosen_days
        return scope if days.empty?

        @applied.merge!(days.transform_values(&:iso8601).symbolize_keys)
        first, last = days.values_at(*DATE_FILTERS).map { |day| day&.in_time_zone(TIME_ZONE) }
        scope.where(session_stats: { last_seen_at: first..last&.end_of_day })
      end

      # The days given, by filter name; a range that ends before it starts is rejected.
      def chosen_days
        days = DATE_FILTERS.index_with { |name| day(name) }.compact
        raise InvalidQueryParameterError.new(field: 'filter.last_seen_to') if days.values != days.values.sort

        days
      end

      def day(name)
        value = @values[name]
        Date.iso8601(value.to_s.strip) if value.present?
      rescue Date::Error
        raise InvalidQueryParameterError.new(field: "filter.#{name}")
      end
    end
  end
end
