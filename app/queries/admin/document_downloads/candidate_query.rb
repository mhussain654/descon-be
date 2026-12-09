# frozen_string_literal: true

module Admin
  module DocumentDownloads
    # The candidates on the Download documents page: the candidate list's own
    # search and stage, country and craft filters (Admin::Candidates::IndexQuery),
    # plus `document_status` -- `with_documents` (a file a ZIP would hold),
    # `without_documents` (none), `pending` (a document waits for review) or
    # `verified` (every submitted document verified).
    class CandidateQuery
      ALLOWED_FILTERS = %w[status country_code craft_code document_status].freeze
      DOCUMENT_STATUSES = %w[with_documents without_documents pending verified].freeze

      def initialize(scope:, params:)
        @base_scope = scope
        @params = params
      end

      # Every match, sorted by name, unpaginated.
      def scope
        @scope ||= document_status_scope(index_query.filtered_scope)
                   .reorder('candidates.full_name ASC, candidates.public_id ASC')
      end

      def applied_filters
        index_query.applied_filters.merge(document_status.present? ? { 'document_status' => document_status } : {})
      end

      private

      def index_query
        @index_query ||= ::Admin::Candidates::IndexQuery.new(
          scope: @base_scope,
          params: ActionController::Parameters.new(search: @params[:search], filter: filters.except('document_status'))
        )
      end

      def filters
        raw = @params[:filter]
        values = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h.compact_blank : {}
        invalid = values.keys - ALLOWED_FILTERS
        raise UnsupportedFilterError.new(filter_name: invalid.first) if invalid.any?

        values
      end

      def document_status
        value = filters['document_status'].to_s.strip.downcase.presence
        return if value.nil?
        raise InvalidQueryParameterError.new(field: 'filter.document_status') unless DOCUMENT_STATUSES.include?(value)

        value
      end

      def document_status_scope(scope)
        case document_status
        when 'with_documents' then scope.where(current_assignments: { id: with_files })
        when 'without_documents'
          scope.where.not(current_assignments: { id: with_files }).or(scope.where(current_assignments: { id: nil }))
        when 'pending' then scope.where(current_assignments: { id: assignments_with('under_verification') })
        when 'verified' then verified_scope(scope)
        else scope
        end
      end

      # Something verified, and nothing waiting or rejected.
      def verified_scope(scope)
        scope.where(current_assignments: { id: assignments_with('verified') })
             .where.not(current_assignments: { id: assignments_with(%w[under_verification rejected]) })
      end

      # The same rule as the ZIP and the page's "with documents" count.
      def with_files = SizeSummary.assignments_with_files('all')

      def assignments_with(statuses)
        CandidateDocument.current_version.joins(:submission_item).where(status_code: statuses)
                         .select(:candidate_assignment_id)
      end
    end
  end
end
