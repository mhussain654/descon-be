# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Texting contacts (developers only): start a batch for the contacts due --
      # in the chosen groups / matching the filters, or only those ticked
      # (`create`, SmsContacts::StartBatch; idempotent per Idempotency-Key) --
      # and list recent contact batches with their progress (`index`).
      class SmsContactBatchesController < ProtectedStaffController
        include AdminContactSmsHandling
        include IdempotentRequestHandling

        RECENT_LIMIT = 50
        CREATE_PARAMS = [:message_code, :locale, :limit, :search, :campaign, { group_ids: [], contact_ids: [] }].freeze

        def index
          authorize_contact_sms
          batches = contact_sms_scope(::BulkSmsBatch).for_contacts.includes(:created_by)
                                                     .order(created_at: :desc).limit(RECENT_LIMIT).to_a
          counts = counts_by_batch(batches.map(&:id))
          render_success(data: batches.map do |batch|
            ::Admin::BulkSms::BatchSerializer.new(batch, counts: counts[batch.id]).as_json
          end)
        end

        def create
          authorize_contact_sms
          render_idempotent_response(scope: 'admin.sms_contact_batches.create', subject: current_user,
                                     fingerprint: batch_params.to_h.to_json, required: true) do
            batch = start_batch
            success_payload(data: ::Admin::BulkSms::BatchSerializer.new(batch, counts: batch.status_counts).as_json,
                            status: :created)
          end
        end

        private

        def batch_params = @batch_params ||= params.expect(sms_batch: CREATE_PARAMS)

        def start_batch
          template = ::SmsContacts::StartBatch.template_for!(batch_params[:message_code],
                                                             field: 'sms_batch.message_code')
          limit = Integer(batch_params[:limit],
                          exception: false) || raise(ValidationError.new(field: 'sms_batch.limit'))
          query = ::SmsContacts::AudienceQuery.new(params: batch_params, template:)
          ::SmsContacts::StartBatch.call(actor: current_user, template:, locale: batch_params[:locale], limit:, query:)
        end

        # { batch_id => { status => count } } for every batch at once.
        def counts_by_batch(batch_ids)
          rows = ::SmsContactDelivery.where(bulk_sms_batch_id: batch_ids).group(:bulk_sms_batch_id, :status).count
          rows.each_with_object(Hash.new { |hash, key| hash[key] = {} }) do |((batch_id, status), count), result|
            result[batch_id][status] = count
          end
        end
      end
    end
  end
end
