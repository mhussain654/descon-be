# frozen_string_literal: true

module Admin
  module DocumentDownloads
    # The documents a ZIP holds: the current version of each submitted
    # document, rejected ones left out. `verified` keeps only verified ones;
    # `document_type_codes`, when given, only those types.
    class DocumentScope
      STATUSES = { 'all' => %w[under_verification verified], 'verified' => %w[verified] }.freeze

      def self.call(document_set, document_type_codes = []) = new(document_set, document_type_codes).call

      def initialize(document_set, document_type_codes = [])
        @document_set = document_set
        @document_type_codes = Array(document_type_codes)
      end

      def call
        scope = CandidateDocument.current_version.joins(:submission_item)
                                 .where(status_code: STATUSES.fetch(@document_set))
        return scope if @document_type_codes.empty?

        scope.where(document_type_id: DocumentType.where(code: @document_type_codes).select(:id))
      end
    end
  end
end
