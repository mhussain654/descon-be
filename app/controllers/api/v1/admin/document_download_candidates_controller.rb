# frozen_string_literal: true

module Api
  module V1
    module Admin
      # The candidates to choose from on the Download documents page, by name,
      # each with the size of their folder, plus the totals and limits the page
      # shows before anything is built. `document_type_codes[]` counts only
      # those document types in the sizes and totals, as the ZIP would hold;
      # `meta.document_types` lists every type to choose from.
      class DocumentDownloadCandidatesController < ProtectedStaffController
        include DocumentDownloadCandidates

        DEFAULT_PAGE_SIZE = 50
        MAX_PAGE_SIZE = 100

        def index
          authorize ::CandidateDocumentDownload, :index?, policy_class: ::Admin::CandidateDocumentDownloadPolicy

          size = page_param(:size) || DEFAULT_PAGE_SIZE
          raise InvalidQueryParameterError.new(field: 'page.size') if size > MAX_PAGE_SIZE

          document_type_codes # refused before anything is loaded

          query = document_download_candidates(params)
          render_page(query, page_param(:number) || 1, size)
        end

        private

        def render_page(query, page, size)
          matches = query.scope
          total = matches.count
          render_collection(data: rows(matches, page, size), pagination: pagination(page, size, total),
                            meta: meta(query, matches, total))
        end

        def document_type_codes
          @document_type_codes ||= ::Admin::DocumentDownloads::DocumentTypeCodes.call(params[:document_type_codes],
                                                                                      field: 'document_type_codes')
        end

        def rows(matches, page, size)
          candidates = matches.unscope(:includes).includes(candidate_assignments: %i[country craft])
                              .offset((page - 1) * size).limit(size).to_a
          ids = candidates.filter_map { |candidate| candidate.current_assignment&.id }
          sizes = ::Admin::DocumentDownloads::SizeSummary.by_assignment(ids, document_type_codes:)
          candidates.map { |candidate| ::Admin::DocumentDownloads::CandidateSerializer.new(candidate, sizes:).as_json }
        end

        def meta(query, matches, total)
          assignment_ids = matches.unscope(:includes, :order).select('current_assignments.id')
          sizes = ::Admin::DocumentDownloads::SizeSummary.total(assignment_ids, document_type_codes:)
          {
            applied_filters: query.applied_filters,
            totals: { candidate_count: total }.merge(sizes), limits:, document_types:
          }
        end

        def limits
          { max_candidates: ::CandidateDocumentDownload::MAX_CANDIDATES,
            max_parts: ::CandidateDocumentDownload::MAX_PARTS,
            seconds_per_file: ::CandidateDocumentDownload::ESTIMATED_SECONDS_PER_FILE,
            bytes_per_second: ::CandidateDocumentDownload::ESTIMATED_BYTES_PER_SECOND,
            kept_for_hours: (::CandidateDocumentDownload::KEPT_FOR / 1.hour).to_i }
        end

        # Every type, by name: a ZIP may still hold documents of one no longer asked for.
        def document_types
          ::DocumentType.order(:name_en, :code).map { |type| { code: type.code, name: type.name_for } }
        end
      end
    end
  end
end
