# frozen_string_literal: true

module SmsContacts
  # Starts one Contact SMS: sends the chosen send.pk message, in the chosen
  # language, to the next `limit` contacts the AudienceQuery says are due (in
  # the chosen groups / matching the filters, or only those ticked), as a
  # BulkSmsBatch with `audience` 'contacts' and one pending SmsContactDelivery
  # each. Paced exactly like a candidate bulk SMS (CandidateSms::StartBulkBatch):
  # one SMS every few seconds, and queued after any batch still sending, under
  # the same lock, so candidate and contact SMS together never go faster than
  # PER_MINUTE.
  #
  # Contacts are not candidates, so only messages the system can fill from the
  # contact book can be sent: no values, or only the contact's `name` -- and
  # then only to contacts with a name.
  class StartBatch < ApplicationService
    VARIABLES = %w[name].freeze
    BULK = CandidateSms::StartBulkBatch
    # Contacts are texted from the brand name, not the short code.
    SENDER = 'masking'

    # The messages Contact SMS can send.
    def self.sendable_templates
      BULK.sendable_templates.select { |template| (template.variables - VARIABLES).empty? }
    end

    def self.template_for!(message_code, field: 'message_code')
      sendable_templates.find { |template| template.message_code == message_code.to_s } ||
        raise(ValidationError.new(message: I18n.t('api.errors.bulk_sms_message_unavailable'), field:))
    end

    def initialize(actor:, template:, locale:, limit:, query:)
      @actor = actor
      @template = template
      @locale = locale.to_s
      @limit = limit
      @query = query
    end

    def call
      validate!
      batch, jobs = BulkSmsBatch.transaction { create_batch }
      ActiveJob.perform_all_later(jobs)
      batch
    end

    private

    def validate!
      unless SmsContactDelivery::LOCALES.include?(@locale) && @template.template_id_for(@locale).present?
        raise ValidationError.new(message: I18n.t('api.errors.sms_contacts_language_unavailable'),
                                  field: 'sms_batch.locale')
      end
      return if @limit.between?(1, BULK::MAX_BATCH_SIZE)

      raise ValidationError.new(message: I18n.t('api.errors.bulk_sms_batch_too_large', limit: BULK::MAX_BATCH_SIZE),
                                field: 'sms_batch.limit')
    end

    def create_batch
      Database::AdvisoryTransactionLock.call(scope: BULK::LOCK_SCOPE, key: 'all')
      contacts = @query.due.limit(@limit).to_a
      raise BulkSmsNothingToSendError if contacts.empty?

      first_send_at = first_send_time
      batch = BulkSmsBatch.create!(batch_attributes(contacts.size, first_send_at))
      ids = insert_deliveries(batch, contacts)
      [batch, scheduled_jobs(ids, first_send_at)]
    end

    # Now, or just after the last SMS of any batch still sending (candidate or contact).
    def first_send_time
      busy_until = BulkSmsBatch.where(sends_until: Time.current..).maximum(:sends_until)
      busy_until ? busy_until + BULK::SEND_INTERVAL_SECONDS.seconds : Time.current
    end

    def batch_attributes(count, first_send_at)
      {
        created_by: @actor, audience: 'contacts', message_code: @template.message_code,
        message_name: @template.custom_name('en'), filters: @query.recorded_filters.merge('locale' => @locale),
        requested_limit: @limit, selected_count: count, send_interval_seconds: BULK::SEND_INTERVAL_SECONDS,
        sends_until: first_send_at + ((count - 1) * BULK::SEND_INTERVAL_SECONDS).seconds
      }
    end

    def insert_deliveries(batch, contacts)
      now = Time.current
      rows = contacts.map do |contact|
        { public_id: SecureRandom.uuid, sms_contact_id: contact.id, bulk_sms_batch_id: batch.id, sent_by_id: @actor.id,
          message_code: @template.message_code, locale: @locale, status: 'pending',
          dedupe_key: "contact_sms:#{batch.public_id}:#{contact.id}",
          variables: { 'name' => contact.full_name.to_s }.slice(*@template.variables),
          created_at: now, updated_at: now }
      end
      SmsContactDelivery.insert_all!(rows, returning: :id).rows.flatten # rubocop:disable Rails/SkipsModelValidations
    end

    def scheduled_jobs(ids, first_send_at)
      ids.each_with_index.map do |id, index|
        DeliveryJob.new(sms_contact_delivery_id: id)
                   .set(wait_until: first_send_at + (index * BULK::SEND_INTERVAL_SECONDS).seconds)
      end
    end
  end
end
