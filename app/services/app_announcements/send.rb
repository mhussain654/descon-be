# frozen_string_literal: true

module AppAnnouncements
  # Sends one staff-written message to the in-app notification list (and phones) of
  # everyone in the audience: the announcement, their notifications and the audit event
  # are saved together or not at all. Refused while the app's notifications are
  # switched off, or when nobody matches.
  class Send < ApplicationService
    INSERT_BATCH = 1_000

    def initialize(actor:, content:, audience:, request_id:)
      @actor = actor
      @content = content
      @audience = audience
      @request_id = request_id
    end

    def call
      ensure_sendable!

      AppAnnouncement.transaction do
        announcement = create_announcement!
        deliver(announcement)
        record_audit!(announcement)
        announcement
      end
    end

    private

    def ensure_sendable!
      unless AppFeatureSetting.current.in_app_notifications_enabled
        raise ValidationError.new(message: I18n.t('api.errors.app_notifications_disabled'))
      end
      return if @audience.recipients.any?

      raise ValidationError.new(message: I18n.t('api.errors.app_announcement_nobody'))
    end

    def create_announcement!
      AppAnnouncement.create!(
        **@content.to_h.symbolize_keys.slice(:title_en, :title_ur, :body_en, :body_ur),
        created_by: @actor, campaign: @actor.selected_campaign,
        filters: @audience.filters, recipient_count: @audience.recipients.size,
        candidate_id: (@audience.recipients.first.first if @audience.single_candidate?)
      )
    end

    def deliver(announcement)
      variables = wording(announcement)
      @audience.recipients.each_slice(INSERT_BATCH) do |slice|
        rows = slice.map { |candidate_id, assignment_id| row(announcement, variables, candidate_id, assignment_id) }
        ids = CandidateNotification.insert_all!(rows, returning: :id).rows.flatten # rubocop:disable Rails/SkipsModelValidations -- built complete here
        push(ids)
      end
    end

    def push(ids)
      return unless PushNotifications::Configuration.enabled?

      jobs = ids.map { |id| PushNotifications::DeliveryJob.new(candidate_notification_id: id) }
      ActiveJob.perform_all_later(jobs)
    end

    # Written in one language, everyone gets that one, whatever language their app
    # is in; written in both, each gets their own. With no title, the app shows the
    # message alone.
    def wording(announcement)
      {
        'title' => by_language(announcement.title_en, announcement.title_ur),
        'body' => by_language(announcement.body_en, announcement.body_ur)
      }
    end

    def by_language(english, urdu) = { 'en' => english || urdu, 'ur' => urdu || english }

    def row(announcement, variables, candidate_id, assignment_id)
      {
        public_id: SecureRandom.uuid, candidate_id:, candidate_assignment_id: assignment_id,
        app_announcement_id: announcement.id,
        message_code: CandidateNotification::ANNOUNCEMENT_CODE,
        dedupe_key: "announcement:#{announcement.public_id}:#{candidate_id}", variables:
      }
    end

    def record_audit!(announcement)
      AuditEvent.create!(
        actor: @actor, entity_type: 'AppAnnouncement', entity_id: announcement.id,
        action_code: 'app_announcement_sent', request_id: @request_id, occurred_at: Time.current,
        metadata: { title: audit_title(announcement), filters: announcement.filters,
                    recipient_count: announcement.recipient_count }
      )
    end

    def audit_title(announcement)
      announcement.title_en || announcement.title_ur || (announcement.body_en || announcement.body_ur).truncate(80)
    end
  end
end
