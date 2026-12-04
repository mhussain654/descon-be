# frozen_string_literal: true

module Admin
  module AuthenticationLogs
    # The Authentication page's Candidates tab: one row per candidate with how
    # many sign-in codes (OTPs) were sent, how many times they signed in, and
    # when they last signed in and last used the app. Counts come from
    # candidate_otp_challenges (one row per code sent) and candidate_sessions
    # (one row per successful sign-in), aggregated once per page in SQL.
    #
    # Sort with `sort` (prefix `-` for newest/largest first); the default is
    # the most recent sign-in first, candidates who never signed in last.
    # Filters (activity and the day last used) are CandidateFilters'.
    class CandidateIndexQuery < ApplicationQuery
      SORT_COLUMNS = Sort.columns(
        'last_login_at' => 'session_stats.last_login_at',
        'last_seen_at' => 'session_stats.last_seen_at',
        # The expressions rather than the SELECT aliases, so the export can also pluck ids in this order.
        'login_count' => 'COALESCE(session_stats.login_count, 0)',
        'otp_count' => 'COALESCE(otp_stats.otp_count, 0)',
        'full_name' => 'candidates.full_name'
      )
      attr_reader :applied_filters

      delegate :pagination, to: :@page

      def initialize(scope:, params:)
        super()
        @scope = scope
        @params = params
        @page = Page.new(params[:page])
        @applied_filters = {}
      end

      # One page of the list.
      def call
        sorted = sorted_scope
        @page.apply(sorted, total_count: @listed.count).to_a
      end

      # Every match, filtered and sorted but not paginated (what the export writes).
      def sorted_scope
        filters = CandidateFilters.new(@params[:filter])
        @listed = filters.apply(apply_search(joined_scope))
        @applied_filters = filters.applied
        Sort.apply(@listed.select(select_sql), @params[:sort], columns: SORT_COLUMNS)
      end

      private

      def joined_scope
        @scope
          .joins(latest_assignment_join)
          .joins(stats_join(otp_stats, 'otp_stats'))
          .joins(stats_join(session_stats, 'session_stats'))
      end

      def select_sql
        <<~SQL.squish
          candidates.id, candidates.public_id, candidates.full_name, candidates.cnic, candidates.mobile_number,
          candidates.active,
          current_assignments.registration_number AS registration_number,
          COALESCE(otp_stats.otp_count, 0) AS otp_count, otp_stats.last_otp_at,
          COALESCE(session_stats.login_count, 0) AS login_count,
          session_stats.last_login_at, session_stats.last_seen_at
        SQL
      end

      def latest_assignment_join
        <<~SQL.squish
          LEFT JOIN candidate_assignments current_assignments ON current_assignments.id = (
            SELECT assignments.id FROM candidate_assignments assignments
            WHERE assignments.candidate_id = candidates.id
            ORDER BY assignments.created_at DESC, assignments.id DESC LIMIT 1
          )
        SQL
      end

      def stats_join(relation, alias_name)
        AggregateJoin.call(table: Candidate.arel_table, relation:, alias_name:, foreign_key: :candidate_id)
      end

      def otp_stats
        CandidateOtpChallenge.where.not(candidate_id: nil).group(:candidate_id)
                             .select('candidate_id, COUNT(*) AS otp_count, MAX(created_at) AS last_otp_at')
      end

      # A new session has no last_seen_at until the app's first request more
      # than five minutes later, so its sign-in time counts as app use too.
      def session_stats
        CandidateSession.group(:candidate_id).select(<<~SQL.squish)
          candidate_id, COUNT(*) AS login_count, MAX(created_at) AS last_login_at,
          MAX(COALESCE(last_seen_at, created_at)) AS last_seen_at
        SQL
      end

      # Name (partial), registration number, or CNIC. CNIC is encrypted
      # deterministically, so it is matched through ActiveRecord's hash
      # condition, never raw SQL.
      def apply_search(scope)
        value = @params[:search].to_s.strip
        return scope if value.blank?

        name = "%#{ActiveRecord::Base.sanitize_sql_like(value)}%"
        number = ::Candidates::RegistrationNumberParser.search_number(value)
        scope.where('candidates.full_name ILIKE :name OR current_assignments.registration_number = :number',
                    name:, number:)
             .or(scope.where(cnic: ::Candidates::CnicNormalizer.call(value)))
      end
    end
  end
end
