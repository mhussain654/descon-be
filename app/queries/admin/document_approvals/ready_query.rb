# frozen_string_literal: true

module Admin
  module DocumentApprovals
    # The candidates ready for approval, whoever has waited longest first, with
    # the candidate list's own search and filters (Admin::Candidates::IndexQuery).
    #
    # Judged over all the candidate's current documents, not one submission (a
    # document uploaded again after a rejection comes in a submission of its
    # own). Ready means every required document they submitted is marked ready or
    # already approved, none is rejected or being replaced, the bank details, when
    # they submitted any, are marked ready too, and something still waits for the
    # approver: a document, or the bank details.
    class ReadyQuery
      # What a row of the list shows, and what Assessment reads to judge an approval.
      LIST_PRELOADS = [:craft, :country, :campaign, :current_workflow_stage,
                       { current_bank_detail: :checked_by,
                         candidate_documents: %i[submission_item checked_by] }].freeze
      ASSESSMENT_PRELOADS = [:country, :current_workflow_stage, :current_bank_detail,
                             { candidate_documents: %i[submission_item document_type] }].freeze

      REQUIRED_DOCUMENTS_SQL = <<~SQL.squish
        FROM candidate_documents documents
        INNER JOIN candidate_document_submission_items items ON items.candidate_document_id = documents.id
        WHERE documents.candidate_assignment_id = current_assignments.id
          AND documents.superseded_at IS NULL AND items.required
      SQL
      WAITING_SQL = "#{REQUIRED_DOCUMENTS_SQL} AND documents.status_code = 'under_verification'".freeze
      UNCHECKED_OR_REJECTED_SQL = <<~SQL.squish.freeze
        #{REQUIRED_DOCUMENTS_SQL} AND (documents.status_code = 'rejected'
          OR (documents.status_code = 'under_verification' AND documents.checked_at IS NULL))
      SQL
      # Uploaded again but not submitted yet.
      BEING_REPLACED_SQL = <<~SQL.squish
        FROM candidate_documents uploads
        INNER JOIN candidate_documents earlier ON earlier.candidate_assignment_id = uploads.candidate_assignment_id
          AND earlier.document_type_id = uploads.document_type_id AND earlier.superseded_at IS NOT NULL
        INNER JOIN candidate_document_submission_items items ON items.candidate_document_id = earlier.id
        WHERE uploads.candidate_assignment_id = current_assignments.id
          AND uploads.superseded_at IS NULL AND uploads.status_code = 'uploaded' AND items.required
      SQL
      BANK_DETAILS_WAITING_SQL = <<~SQL.squish
        FROM candidate_bank_details bank_details
        WHERE bank_details.candidate_assignment_id = current_assignments.id
          AND bank_details.superseded_at IS NULL AND bank_details.status_code = 'submitted'
      SQL
      READY_SQL = <<~SQL.squish.freeze
        EXISTS (SELECT 1 #{REQUIRED_DOCUMENTS_SQL})
        AND NOT EXISTS (SELECT 1 #{UNCHECKED_OR_REJECTED_SQL})
        AND NOT EXISTS (SELECT 1 #{BEING_REPLACED_SQL})
        AND NOT EXISTS (SELECT 1 #{BANK_DETAILS_WAITING_SQL} AND bank_details.checked_at IS NULL)
        AND (EXISTS (SELECT 1 #{WAITING_SQL}) OR EXISTS (SELECT 1 #{BANK_DETAILS_WAITING_SQL}))
      SQL
      READY_AT_SQL = <<~SQL.squish.freeze
        GREATEST((SELECT MAX(documents.checked_at) #{WAITING_SQL}),
                 (SELECT MAX(bank_details.checked_at) #{BANK_DETAILS_WAITING_SQL}))
      SQL

      def initialize(scope:, search: nil, filters: {})
        @base_scope = scope
        @search = search
        @filters = filters
      end

      def scope
        @scope ||= index_query.filtered_scope.where(active: true).where(READY_SQL)
      end

      delegate :count, to: :scope

      # Candidates with their `ready_at`; with `public_ids`, only those.
      def page(limit:, offset: 0, public_ids: nil, preloads: ASSESSMENT_PRELOADS)
        rows = public_ids.nil? ? scope : scope.where(public_id: public_ids)
        rows.unscope(:includes)
            .includes(candidate_assignments: preloads)
            .select('candidates.*', "#{READY_AT_SQL} AS ready_at")
            .reorder(Arel.sql("#{READY_AT_SQL} ASC, candidates.public_id ASC"))
            .offset(offset).limit(limit).to_a
      end

      private

      def index_query
        ::Admin::Candidates::IndexQuery.new(
          scope: @base_scope, params: ActionController::Parameters.new(search: @search, filter: @filters)
        )
      end
    end
  end
end
