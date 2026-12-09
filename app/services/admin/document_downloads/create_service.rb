# frozen_string_literal: true

module Admin
  module DocumentDownloads
    # Records a ZIP request and queues its builds. `candidates` is the page's
    # list (Admin::DocumentDownloads::CandidateQuery#scope), filtered or narrowed
    # to the ticked candidates. With `with_documents` only those with a file in
    # the chosen set go in; with `everyone` the rest get an empty folder. More
    # than MAX_CANDIDATES are split, in the list's order, into parts of
    # MAX_CANDIDATES -- one ZIP each, built on its own -- so nobody is missed or
    # repeated; at most MAX_PARTS. Audited with the filter names only, never
    # their values (a search may be a CNIC).
    class CreateService < ApplicationService
      # What was asked for: from which list, which documents, which candidates, which filter names,
      # and the craft filtered on (for the file name), if any.
      Choice = Data.define(:candidates, :document_set, :candidate_set, :filter_codes, :craft_name)

      def initialize(actor:, campaign:, choice:, request_id:)
        @actor = actor
        @campaign = campaign
        @choice = choice
        @request_id = request_id
      end

      # The ZIPs, one per part, in order.
      def call
        validate!
        group_id = SecureRandom.uuid
        downloads = CandidateDocumentDownload.transaction do
          parts.each_with_index.map { |part, index| create_part!(part, index + 1, group_id) }
        end
        downloads.each { |download| BuildArchiveJob.perform_later(download.id) }
        downloads
      end

      private

      def validate!
        validate_sets!
        raise ValidationError.new(message: I18n.t("api.errors.#{nobody_message}")) if matches.empty?
        return if matches.size <= limit

        raise ValidationError.new(message: I18n.t('api.errors.document_download_too_many', count: limit))
      end

      def validate_sets!
        unless CandidateDocumentDownload::DOCUMENT_SETS.include?(@choice.document_set)
          raise InvalidQueryParameterError.new(field: 'document_download.document_set')
        end
        return if CandidateDocumentDownload::CANDIDATE_SETS.include?(@choice.candidate_set)

        raise InvalidQueryParameterError.new(field: 'document_download.candidate_set')
      end

      def nobody_message
        with_documents_only? ? 'document_download_no_documents' : 'document_download_nobody'
      end

      def with_documents_only? = @choice.candidate_set == 'with_documents'

      def limit = CandidateDocumentDownload::MAX_CANDIDATES * CandidateDocumentDownload::MAX_PARTS

      # [candidate id, current assignment id], in the list's order; one past the limit is enough to refuse.
      def matches
        @matches ||= begin
          scope = @choice.candidates.unscope(:includes)
          if with_documents_only?
            scope = scope.where(current_assignments: { id: SizeSummary.assignments_with_files(@choice.document_set) })
          end
          scope.limit(limit + 1).pluck('candidates.id', 'current_assignments.id')
        end
      end

      def parts = @parts ||= matches.each_slice(CandidateDocumentDownload::MAX_CANDIDATES).to_a

      def create_part!(part, number, group_id)
        sizes = SizeSummary.total(part.filter_map(&:last))
        CandidateDocumentDownload.create!(
          group_id:, requested_by: @actor, campaign: @campaign, document_set: @choice.document_set,
          candidate_set: @choice.candidate_set, craft_name: @choice.craft_name,
          part_number: number, part_count: parts.size,
          candidate_ids: part.map(&:first), candidate_count: part.size,
          estimated_byte_size: sizes.dig(@choice.document_set.to_sym, :byte_size), filter_codes: @choice.filter_codes
        ).tap { |download| record_audit!(download) }
      end

      def record_audit!(download)
        AuditEvent.create!(
          actor: @actor, entity_type: 'CandidateDocumentDownload', entity_id: download.id,
          action_code: 'candidate_documents_download_requested', request_id: @request_id, occurred_at: Time.current,
          metadata: download.slice(:candidate_count, :document_set, :candidate_set, :part_number, :part_count,
                                   :filter_codes)
        )
      end
    end
  end
end
