# frozen_string_literal: true

module Admin
  module Candidates
    # rubocop:disable Metrics/ClassLength -- #summary's addition pushed this over;
    # same precedent as Admin::Payments::IndexQuery.
    class IndexQuery < ApplicationQuery
      DEFAULT_PAGE_SIZE = 20
      MAX_PAGE_SIZE = 100
      ALLOWED_FILTERS = (%w[status country_code project_code craft_code boarding_pass registration_number sms_sender] +
                         RegisteredDateFilter::NAMES).freeze
      BOARDING_PASS_FILTERS = %w[uploaded missing].freeze
      # Digits with the usual phone punctuation (+, spaces, dashes, brackets).
      MOBILE_SEARCH_FORMAT = /\A\+?[\d\s()-]+\z/
      ALLOWED_SORTS = %w[created_at full_name registration_number].freeze
      REFERENCE_FILTER_SQL = {
        'country_code' => 'current_assignments.country_id = ?',
        'project_code' => 'current_assignments.project_id = ?',
        'craft_code' => 'current_assignments.craft_id = ?'
      }.freeze
      attr_reader :pagination, :applied_filters

      # `stage_codes`: the stages the summary lists (the working campaign's
      # country, Admin::CampaignSelection#stage_codes); nil lists every stage.
      def initialize(scope:, params:, stage_codes: nil)
        super()
        @scope = scope
        @params = params
        @stage_codes = stage_codes
        @pagination = {}
        @applied_filters = {}
      end

      def call
        paginate(apply_sort(filtered_scope))
      end

      # Every match in the list's order, unpaginated -- for the CSV export.
      def sorted_scope
        apply_sort(filtered_scope)
      end

      # Every active filter and the search applied, but neither sorted nor
      # paginated -- for callers (the bulk-call page) that add their own.
      def filtered_scope
        apply_filters(apply_search(preloaded_scope))
      end

      # Zero-filled counts per `candidates.status_code`, scoped by every
      # active filter except `status` (DocumentReviewQueueQuery#summary's
      # convention). Not Admin::Reports::StatusSummaryQuery -- that INNER
      # JOINs the same current_assignments alias this scope already LEFT
      # JOINs (double-join error) and groups by a different column.
      def summary
        scope = filters.except('status').reduce(preloaded_scope) { |s, (name, value)| filter_scope(s, name, value) }
        counts = scope.group(:status_code).count
        WorkflowStage::CANONICAL_STAGES.filter_map do |stage|
          code = stage.fetch(:code)
          count = counts.fetch(code, 0)
          # A retired stage, or one outside the campaign's country, only shows while somebody is at it.
          { code:, count: } if count.positive? || listed_stage?(code)
        end
      end

      # Among candidates whose flight is recorded: how many have uploaded their
      # boarding pass and how many have not, under every active filter except
      # `boarding_pass` itself (same convention as #summary).
      def boarding_pass_summary
        scope = filters.except('boarding_pass').reduce(preloaded_scope) do |current, (name, value)|
          filter_scope(current, name, value)
        end
        BOARDING_PASS_FILTERS.to_h { |state| [state.to_sym, boarding_pass_scope(scope, state).count] }
      end

      private

      def listed_stage?(code)
        return false if WorkflowStage::RETIRED_CODES.include?(code)

        @stage_codes.nil? || @stage_codes.include?(code)
      end

      def preloaded_scope
        CurrentAssignmentScope.call(scope: @scope)
      end

      # cnic/passport_number are deterministically encrypted (MPS-901), so they can only be
      # matched via ActiveRecord's own hash-condition `where` (which transparently encrypts the
      # query value) -- never as a raw SQL string comparison, which would compare plaintext
      # against ciphertext and silently match nothing. full_name, registration_number and
      # mobile_number aren't encrypted, so they stay a single raw clause combined with `.or`.
      def apply_search(scope)
        value = @params[:search].to_s.strip
        return scope if value.blank?

        scope
          .where(name_or_number_clause, **plain_text_matches(value))
          .or(scope.where(cnic: ::Candidates::CnicNormalizer.call(value)))
          .or(scope.where(passport_number: value.upcase.gsub(/\s+/, '')))
      end

      # Part of the name, the file number, and a phone-like search's mobile number.
      def plain_text_matches(value)
        { name: "%#{ActiveRecord::Base.sanitize_sql_like(value)}%",
          number: ::Candidates::RegistrationNumberParser.search_number(value),
          mobile: mobile_match(value) }
      end

      # A phone-like search of 7 to 12 digits (a whole number in any spelling --
      # 0300 1234567, 923001234567, +92 300 1234567 -- or a part of one) matches
      # the stored +92 number by its last 10 digits. Fewer digits would collide
      # with file numbers; 13 is a CNIC. nil (matching nothing) otherwise.
      def mobile_match(value)
        return unless value.match?(MOBILE_SEARCH_FORMAT)

        digits = value.delete('^0-9')
        return unless digits.length.between?(7, 12)

        "%#{digits.last(::PhoneNumbers::Normalizer::NATIONAL_SIGNIFICANT_DIGITS_LENGTH)}%"
      end

      def name_or_number_clause
        <<~SQL.squish
          candidates.full_name ILIKE :name OR current_assignments.registration_number = :number
          OR candidates.mobile_number LIKE :mobile
        SQL
      end

      def apply_filters(scope)
        filters.reduce(scope) { |current, (name, value)| filter_scope(current, name, value) }
      end

      def filters
        raw = @params[:filter]
        return {} unless raw.respond_to?(:to_unsafe_h)

        raw.to_unsafe_h.compact_blank.tap do |values|
          invalid = values.keys - ALLOWED_FILTERS
          raise UnsupportedFilterError.new(filter_name: invalid.first) if invalid.any?

          RegisteredDateFilter.validate!(values)
          @applied_filters = values
        end
      end

      def filter_scope(scope, name, value)
        return boarding_pass_scope(scope, value.to_s.strip.downcase) if name == 'boarding_pass'
        return registered_scope(scope, name, value) if RegisteredDateFilter::NAMES.include?(name)
        return status_scope(scope, value) if name == 'status'
        return registration_number_scope(scope, value) if name == 'registration_number'
        return sms_sender_scope(scope, value) if name == 'sms_sender'

        scope.where(REFERENCE_FILTER_SQL.fetch(name), reference_id(name, value))
      end

      def status_scope(scope, value)
        status = value.to_s.strip.downcase
        raise InvalidQueryParameterError.new(field: 'filter.status') unless WorkflowStage.exists?(code: status)

        scope.where(status_code: status)
      end

      # One registration (file) number, or an inclusive range such as `900001-900050`.
      def registration_number_scope(scope, value)
        range = ::Candidates::RegistrationNumberRange.call(value)
        raise InvalidQueryParameterError.new(field: 'filter.registration_number') unless range

        scope.where(current_assignments: { registration_number: range })
      end

      # Candidates whose SMS go out from the brand name (masking) or the short code.
      def sms_sender_scope(scope, value)
        sender = value.to_s.strip.downcase
        raise InvalidQueryParameterError.new(field: 'filter.sms_sender') unless ::Candidate.sms_senders.key?(sender)

        scope.where(sms_sender: sender)
      end

      # Candidates registered (added or imported) in the given days -- one import batch.
      def registered_scope(scope, name, value)
        scope.where(candidates: { created_at: RegisteredDateFilter.range(name, value) })
      end

      # `uploaded` / `missing` among candidates whose flight staff have recorded.
      def boarding_pass_scope(scope, state)
        raise InvalidQueryParameterError.new(field: 'filter.boarding_pass') unless BOARDING_PASS_FILTERS.include?(state)

        details = CandidateFlightDetail.where(boarding_pass_uploaded_at: nil)
        details = CandidateFlightDetail.where.not(boarding_pass_uploaded_at: nil) if state == 'uploaded'
        scope.where(current_assignments: { id: details.select(:candidate_assignment_id) })
      end

      def reference_id(filter_name, value)
        model = { 'country_code' => Country, 'project_code' => Project, 'craft_code' => Craft }.fetch(filter_name)
        record = model.find_by(code: value.to_s.strip.downcase)
        raise InvalidQueryParameterError.new(field: "filter.#{filter_name}") if record.blank?

        record.id
      end

      def apply_sort(scope)
        raw = @params[:sort].to_s.strip
        return scope.order(created_at: :desc, public_id: :asc) if raw.blank?

        direction = raw.start_with?('-') ? :desc : :asc
        field = raw.delete_prefix('-')
        raise UnsupportedSortError.new(sort_name: field) unless ALLOWED_SORTS.include?(field)

        return registration_number_sort(scope, direction) if field == 'registration_number'

        scope.order(field => direction, public_id: :asc)
      end

      def registration_number_sort(scope, direction)
        if direction == :asc
          return scope.order(Arel.sql('current_assignments.registration_number ASC NULLS LAST'),
                             public_id: :asc)
        end

        scope.order(Arel.sql('current_assignments.registration_number DESC NULLS LAST'), public_id: :asc)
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
    # rubocop:enable Metrics/ClassLength
  end
end
