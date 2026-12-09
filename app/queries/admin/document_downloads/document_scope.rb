# frozen_string_literal: true

module Admin
  module DocumentDownloads
    # The documents a ZIP holds: the current version of each submitted
    # document, rejected ones left out. `verified` keeps only verified ones.
    class DocumentScope
      STATUSES = { 'all' => %w[under_verification verified], 'verified' => %w[verified] }.freeze

      def self.call(document_set) = new(document_set).call

      def initialize(document_set)
        @document_set = document_set
      end

      def call
        CandidateDocument.current_version.joins(:submission_item).where(status_code: STATUSES.fetch(@document_set))
      end
    end
  end
end
