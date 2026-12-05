# frozen_string_literal: true

# The candidate app's "allow notifications" pop-up: whether it is shown and what
# it says. Developers edit it in Advanced settings and the app reads it with its
# notification list, so a change needs neither a deploy nor an app release.
# One row, created by the first save; until then DEFAULTS are served.
class PushPermissionPromptSetting < ApplicationRecord
  TITLE_LIMIT = 80
  BODY_LIMIT = 300

  DEFAULTS = {
    show_prompt: true,
    title_en: 'Get updates on your phone',
    title_ur: 'اپنے فون پر اطلاع پائیں',
    body_en: 'Allow notifications and we will tell you when your documents are approved, when an ' \
             'appointment is booked, when a fee is due and when your visa and flight are ready.',
    body_ur: 'اطلاعات کی اجازت دیں تاکہ دستاویزات کی منظوری، اپائنٹمنٹ، فیس، ویزا اور فلائٹ کی خبر آپ کو فوراً مل سکے۔'
  }.freeze

  belongs_to :updated_by, class_name: 'User', optional: true

  normalizes :title_en, :title_ur, :body_en, :body_ur, with: ->(text) { text.strip }

  validates :singleton_guard, inclusion: { in: [true] }
  validates :show_prompt, inclusion: { in: [true, false] }
  validates :title_en, :title_ur, presence: true, length: { maximum: TITLE_LIMIT }
  validates :body_en, :body_ur, presence: true, length: { maximum: BODY_LIMIT }

  before_destroy :raise_readonly_record

  # What the app and the admin page show; reading never writes a row.
  def self.effective
    first || new(DEFAULTS)
  end

  # The row to save into. Race-safe: a concurrent first save loses the
  # unique-index race and reads back the winner's row.
  def self.current
    first || create!(DEFAULTS.merge(singleton_guard: true))
  rescue ActiveRecord::RecordNotUnique
    first!
  end

  # The shape sent to the app and the admin page.
  def prompt
    { show: show_prompt, title: { en: title_en, ur: title_ur }, body: { en: body_en, ur: body_ur } }
  end

  private

  def raise_readonly_record
    raise ActiveRecord::ReadOnlyRecord, "#{self.class.name} is a singleton and cannot be destroyed"
  end
end
