# frozen_string_literal: true

module Api
  module V1
    module Admin
      # The Download documents page's ZIPs: those asked for (`index`, newest
      # first, in the working campaign), one ZIP's progress (`show`) and asking
      # for new ones (`create`: one ZIP, or a part per MAX_CANDIDATES) and deleting
      # a ready one early (`destroy`). The candidates to choose from are
      # DocumentDownloadCandidatesController's.
      class DocumentDownloadsController < ProtectedStaffController
        include IdempotentRequestHandling
        include DocumentDownloadCandidates

        PAGE_SIZE = 20

        def index
          authorize_downloads
          page = page_param(:number) || 1
          scope = history.includes(:requested_by)
          records = scope.newest_first.offset((page - 1) * PAGE_SIZE).limit(PAGE_SIZE)

          render_collection(data: records.map { |record| serialized(record) },
                            pagination: pagination(page, PAGE_SIZE, scope.count))
        end

        def show
          authorize_downloads
          render_success(data: serialized(download))
        end

        def create
          authorize_downloads
          fingerprint = Digest::SHA256.hexdigest(create_params.to_h.to_json)
          render_idempotent_response(scope: 'admin.document_downloads.create', subject: current_user,
                                     fingerprint:, required: true) do
            success_payload(data: create_downloads!.map { |record| serialized(record) }, status: :created)
          end
        end

        # Deletes a ready ZIP's file now; the row stays as history.
        def destroy
          authorize(::CandidateDocumentDownload, policy_class: ::Admin::CandidateDocumentDownloadPolicy)
          deleted = ::Admin::DocumentDownloads::DeleteService.call(actor: current_user, download:,
                                                                   request_id: request.request_id)
          render_success(data: serialized(deleted))
        end

        private

        def authorize_downloads
          authorize(::CandidateDocumentDownload, policy_class: ::Admin::CandidateDocumentDownloadPolicy)
        end

        def create_downloads!
          ::Admin::DocumentDownloads::CreateService.call(actor: current_user, campaign: campaign_selection.campaign,
                                                         choice:, request_id: request.request_id)
        end

        def choice
          ::Admin::DocumentDownloads::CreateService::Choice.new(
            candidates: chosen_candidates, document_set: create_params[:document_set].to_s,
            candidate_set: create_params[:candidate_set].presence || 'with_documents', filter_codes:, craft_name:,
            document_type_codes: create_params[:document_type_codes]
          )
        end

        # Ticked candidates in the page's list, or everyone its search and filters match.
        def chosen_candidates
          return chosen_query.scope.where(public_id: create_params[:candidate_ids]) if chosen_by_hand?

          chosen_query.scope
        end

        def chosen_query
          @chosen_query ||= document_download_candidates(create_params)
        end

        def craft_name
          code = chosen_query.applied_filters['craft_code']
          ::Craft.find_by(code:)&.name_en if code.present?
        end

        def chosen_by_hand? = create_params.key?(:candidate_ids)

        # Which filters were used, never their values: a search may be a CNIC.
        def filter_codes
          return ['chosen'] if chosen_by_hand?

          codes = chosen_query.applied_filters.keys.map(&:to_s)
          create_params[:search].to_s.strip.present? ? codes | ['search'] : codes
        end

        def create_params
          @create_params ||= params.expect(document_download: [:document_set, :candidate_set, :search,
                                                               { candidate_ids: [], filter: {},
                                                                 document_type_codes: [] }])
        end

        def history
          campaign_selection.apply_to_campaign_records(downloads, owner: :requested_by)
        end

        def download = downloads.find_by!(public_id: params.expect(:id))

        def downloads
          policy_scope(::CandidateDocumentDownload, policy_scope_class: ::Admin::CandidateDocumentDownloadPolicy::Scope)
        end

        def serialized(record)
          ::Admin::DocumentDownloads::DownloadSerializer.new(record).as_json
        end
      end
    end
  end
end
