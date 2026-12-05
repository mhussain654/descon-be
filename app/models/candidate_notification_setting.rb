# frozen_string_literal: true

# One automatic notification as a developer set it in Advanced settings: whether
# it goes to the app's list and to the phone, and any new wording. A blank text
# (or one equal to the built-in wording) means the built-in wording in
# config/locales/candidate_notifications.*.yml. `plain_body` is used when a
# value the body names, such as a date, is not known.
class CandidateNotificationSetting < ApplicationRecord
  TITLE_LIMIT = 80
  BODY_LIMIT = 300
  LOCALES = %w[en ur].freeze
  # column prefix => locale file key
  PARTS = { 'title' => 'title', 'body' => 'body', 'plain_body' => 'body_without_details' }.freeze
  TEXT_FIELDS = PARTS.keys.product(LOCALES).map { |part, locale| "#{part}_#{locale}" }.freeze
  PLACEHOLDER = /%\{(\w+)\}/

  belongs_to :updated_by, class_name: 'User', optional: true

  before_validation :drop_built_in_wording

  validates :message_code, inclusion: { in: CandidateNotifications::Catalog::CODES }, uniqueness: true
  validates :in_app_enabled, :push_enabled, inclusion: { in: [true, false] }
  validates :title_en, :title_ur, length: { maximum: TITLE_LIMIT }
  validates :body_en, :body_ur, :plain_body_en, :plain_body_ur, length: { maximum: BODY_LIMIT }
  validate :only_known_placeholders

  # The saved row, or an unsaved one with the defaults; reading never writes.
  def self.for(message_code)
    find_by(message_code:) || with_defaults(message_code)
  end

  def self.with_defaults(message_code)
    enabled = CandidateNotifications::Catalog.default_on?(message_code)
    new(message_code:, in_app_enabled: enabled, push_enabled: enabled)
  end

  # The row to save into. Race-safe: a concurrent first save reads the winner's row.
  def self.row_for(message_code)
    find_by(message_code:) || with_defaults(message_code).tap(&:save!)
  rescue ActiveRecord::RecordNotUnique
    find_by!(message_code:)
  end

  def self.built_in(message_code, part, locale)
    I18n.t("candidate_notifications.#{message_code}.#{PARTS.fetch(part)}", locale:, default: '')
  end

  # The values the built-in body names, e.g. ["date"]; no other may be used.
  def self.placeholders(message_code)
    built_in(message_code, 'body', 'en').scan(PLACEHOLDER).flatten.uniq
  end

  # The wording in force for `part` ("title", "body" or "plain_body").
  def wording(part, locale)
    public_send(:"#{part}_#{locale}").presence || self.class.built_in(message_code, part, locale)
  end

  def reworded? = TEXT_FIELDS.any? { |field| self[field].present? }

  private

  def drop_built_in_wording
    PARTS.keys.product(LOCALES).each do |part, locale|
      field = "#{part}_#{locale}"
      text = self[field].to_s.strip
      self[field] = text.empty? || text == self.class.built_in(message_code, part, locale) ? nil : text
    end
  end

  # A misspelt %{...} would reach candidates as typed.
  def only_known_placeholders
    allowed = self.class.placeholders(message_code)
    TEXT_FIELDS.each do |field|
      used = self[field].to_s.scan(PLACEHOLDER).flatten
      unknown = field.start_with?('body_') ? used - allowed : used
      errors.add(field, :invalid) if unknown.any?
    end
  end
end
