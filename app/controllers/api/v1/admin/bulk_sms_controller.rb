# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Bulk SMS (developers only): the messages that can be sent in bulk
      # (`templates`), the candidates matching any filters (stage optional) with
      # whether each was already sent the chosen message (`candidates`), start a
      # batch for the next few of them -- first SMS or sent again (`create`), and
      # read batches (`index`, `show`). Starting a batch only queues the SMS,
      # one every few seconds (see CandidateSms::StartBulkBatch).
      class BulkSmsController < ProtectedStaffController
        include IdempotentRequestHandling

        RECENT_BATCH_LIMIT = 50
        CREATE_PARAMS = [:message_code, :workflow_stage_code, :limit, :search, :sent, :sent_before,
                         { filter: %i[country_code project_code craft_code registered_from registered_to] }].freeze

        def index
          authorize_bulk_sms

          batches = batch_scope.includes(:created_by).order(created_at: :desc).limit(RECENT_BATCH_LIMIT)
          counts = counts_by_batch(batches.map(&:id))
          render_success(data: batches.map { |batch| serialized_batch(batch, counts.fetch(batch.id, {})) })
        end

        def show
          authorize_bulk_sms

          batch = batch_scope.find_by!(public_id: params.expect(:id))
          items = batch.deliveries.includes(:candidate).order(:id)
          render_success(
            data: serialized_batch(batch, batch.status_counts)
                  .merge(items: items.map { |item| ::Admin::BulkSms::BatchItemSerializer.new(item).as_json })
          )
        end

        def templates
          authorize_bulk_sms

          render_success(data: ::CandidateSms::StartBulkBatch.sendable_templates.map do |template|
            ::Admin::BulkSms::TemplateSerializer.new(template).as_json
          end)
        end

        def candidates
          authorize_bulk_sms

          message_code = sendable_message_code!(params.expect(:message_code))
          query = eligible_query(message_code:, query_params: params)
          rows = ::Admin::BulkSms::CandidateRowsSerializer.new(query.call, message_code:).as_json
          render_collection(data: rows, pagination: query.pagination, meta: candidates_meta(query))
        end

        def create
          authorize_bulk_sms

          render_idempotent_response(scope: 'admin.bulk_sms.create', subject: current_user,
                                     fingerprint: create_params.to_h.to_json, required: true) do
            batch = start_batch
            success_payload(data: serialized_batch(batch, batch.status_counts), status: :created)
          end
        end

        private

        def authorize_bulk_sms = authorize(::BulkSmsBatch, policy_class: ::Admin::BulkSmsPolicy)

        def candidates_meta(query)
          { summary: query.summary, batch_limit: ::CandidateSms::StartBulkBatch::MAX_BATCH_SIZE,
            per_minute: ::CandidateSms::StartBulkBatch::PER_MINUTE,
            applied_filters: query.narrowing_filters.merge('status' => query.stage_code).merge(query.send_mode) }
        end

        def start_batch
          message_code = create_params.fetch(:message_code).to_s
          ::CandidateSms::StartBulkBatch.call(
            actor: current_user, message_code:, limit: requested_limit,
            query: eligible_query(message_code:, query_params: create_query_params)
          )
        end

        # A message that cannot be sent in bulk lists nobody, rather than a misleading list.
        def sendable_message_code!(code)
          return code if ::CandidateSms::StartBulkBatch.sendable_templates.any? { |t| t.message_code == code }

          raise ValidationError.new(message: I18n.t('api.errors.bulk_sms_message_unavailable'), field: 'message_code')
        end

        def eligible_query(message_code:, query_params:)
          ::Admin::BulkSms::EligibleCandidatesQuery.new(
            scope: campaign_selection.apply(policy_scope(::Candidate, policy_scope_class: ::Admin::CandidatePolicy::Scope)),
            params: query_params, message_code:
          )
        end

        # The create body spelled the way the candidate list's filters are, so the same query serves both.
        def create_query_params
          filter = create_params[:filter].to_h.merge('status' => create_params[:workflow_stage_code].to_s)
          ActionController::Parameters.new(filter:, search: create_params[:search],
                                           sent: create_params[:sent].presence || 'not_sent',
                                           sent_before: create_params[:sent_before])
        end

        def create_params
          @create_params ||= params.expect(bulk_sms: CREATE_PARAMS)
        end

        def requested_limit
          Integer(create_params[:limit], exception: false) || raise(ValidationError.new(field: 'bulk_sms.limit'))
        end

        # Candidate batches only: Contact SMS batches are on their own page.
        def batch_scope
          policy_scope(::BulkSmsBatch, policy_scope_class: ::Admin::BulkSmsPolicy::Scope).for_candidates
        end

        def counts_by_batch(batch_ids)
          rows = ::CandidateSmsDelivery.where(bulk_sms_batch_id: batch_ids).group(:bulk_sms_batch_id, :status).count
          rows.each_with_object(Hash.new { |hash, key| hash[key] = {} }) do |((batch_id, status), count), result|
            result[batch_id][status] = count
          end
        end

        def serialized_batch(batch, counts)
          ::Admin::BulkSms::BatchSerializer.new(batch, counts:).as_json
        end
      end
    end
  end
end
