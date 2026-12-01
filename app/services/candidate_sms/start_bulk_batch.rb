# frozen_string_literal: true

module CandidateSms
  # Starts one bulk SMS: takes the first `limit` candidates the query says are
  # due (still to send to, or to send again), records them as a BulkSmsBatch
  # with one pending CandidateSmsDelivery each, and queues one DeliveryJob per
  # SMS, SEND_INTERVAL_SECONDS apart. send.pk has no bulk API, so SMS go out one
  # by one at about PER_MINUTE a minute -- under the account's rate limit, with
  # room left for the automatic progress SMS and login codes.
  #
  # Batches are serialized: a new batch starts after the last SMS of any batch
  # still sending (`sends_until`), so two batches never double the rate and no
  # candidate is picked twice.
  #
  # Only messages the system can fill on its own can be sent in bulk: a
  # template id in at least one language and values limited to the candidate's
  # name and country (BULK_VARIABLES). Each candidate gets their own language's
  # template, or the other one when theirs is not set up.
  class StartBulkBatch < ApplicationService
    PER_MINUTE = 20
    SEND_INTERVAL_SECONDS = 60 / PER_MINUTE
    MAX_BATCH_SIZE = 500
    BULK_VARIABLES = %w[name country].freeze
    LOCK_SCOPE = 'candidate_sms:bulk_batch'

    # The messages a bulk SMS can send.
    def self.sendable_templates
      SendManual.sendable_templates.select { |template| (template.variables - BULK_VARIABLES).empty? }
    end

    def initialize(actor:, message_code:, query:, limit:)
      @actor = actor
      @message_code = message_code.to_s
      @query = query
      @limit = limit
    end

    def call
      template = sendable_template!
      ensure_limit!
      batch, jobs = BulkSmsBatch.transaction { create_batch(template) }
      enqueue(jobs)
      batch
    end

    private

    def sendable_template!
      template = self.class.sendable_templates.find { |candidate| candidate.message_code == @message_code }
      template || raise(ValidationError.new(message: I18n.t('api.errors.bulk_sms_message_unavailable'),
                                            field: 'bulk_sms.message_code'))
    end

    def ensure_limit!
      return if @limit.between?(1, MAX_BATCH_SIZE)

      raise ValidationError.new(message: I18n.t('api.errors.bulk_sms_batch_too_large', limit: MAX_BATCH_SIZE),
                                field: 'bulk_sms.limit')
    end

    def create_batch(template)
      Database::AdvisoryTransactionLock.call(scope: LOCK_SCOPE, key: 'all')
      candidates = @query.next_candidates(@limit).to_a
      raise BulkSmsNothingToSendError if candidates.empty?

      first_send_at = first_send_time
      batch = BulkSmsBatch.create!(batch_attributes(template, candidates.size, first_send_at))
      ids = insert_deliveries(batch, template, candidates)
      [batch, scheduled_jobs(ids, first_send_at)]
    end

    # Now, or just after the last SMS of a batch still sending.
    def first_send_time
      busy_until = BulkSmsBatch.where(sends_until: Time.current..).maximum(:sends_until)
      busy_until ? busy_until + SEND_INTERVAL_SECONDS.seconds : Time.current
    end

    def batch_attributes(template, count, first_send_at)
      {
        created_by: @actor, message_code: @message_code, message_name: template.custom_name('en'),
        workflow_stage_code: @query.stage_code, filters: @query.narrowing_filters.merge(@query.send_mode),
        requested_limit: @limit, selected_count: count, send_interval_seconds: SEND_INTERVAL_SECONDS,
        sends_until: first_send_at + ((count - 1) * SEND_INTERVAL_SECONDS).seconds
      }
    end

    # Rows built complete here, in one insert rather than one per candidate.
    def insert_deliveries(batch, template, candidates)
      rows = candidates.map { |candidate| delivery_row(batch, template, candidate) }
      CandidateSmsDelivery.insert_all!(rows, returning: :id).rows.flatten # rubocop:disable Rails/SkipsModelValidations
    end

    def delivery_row(batch, template, candidate)
      assignment = candidate.current_assignment
      locale = locale_for(template, candidate)
      now = Time.current
      {
        public_id: SecureRandom.uuid, candidate_id: candidate.id, candidate_assignment_id: assignment.id,
        bulk_sms_batch_id: batch.id, sent_by_id: @actor.id, message_code: @message_code, locale:,
        dedupe_key: "bulk_sms:#{batch.public_id}:#{candidate.id}", status: 'pending',
        variables: values(template, assignment, candidate, locale), created_at: now, updated_at: now
      }
    end

    def locale_for(template, candidate)
      preferred = ScheduleDelivery.locale_for(candidate)
      return preferred if template.template_id_for(preferred).present?

      (CandidateSmsDelivery::LOCALES - [preferred]).first
    end

    def values(template, assignment, candidate, locale)
      all = { 'name' => candidate.full_name.to_s, 'country' => ScheduleDelivery.country_name(assignment, locale).to_s }
      all.slice(*template.variables)
    end

    def scheduled_jobs(ids, first_send_at)
      ids.each_with_index.map do |id, index|
        DeliveryJob.new(candidate_sms_delivery_id: id)
                   .set(wait_until: first_send_at + (index * SEND_INTERVAL_SECONDS).seconds)
      end
    end

    # After the transaction commits (Solid Queue writes to its own database, so
    # a job enqueued inside it would outlive a rollback).
    def enqueue(jobs) = ActiveJob.perform_all_later(jobs)
  end
end
