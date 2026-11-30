# frozen_string_literal: true

# One send.pk message (the OTP or a progress SMS): the ids of its English and
# Urdu templates, approved in send.pk's dashboard, and whether it is sent
# automatically when the candidate reaches its stage (`enabled`). Any message
# with a template id can also be sent by hand from the candidate page,
# whether or not it is sent automatically (CandidateSms::SendManual).
# Edited by developers in App Settings; read by Sms::Configuration and
# CandidateSms::ScheduleDelivery. The built-in messages are fixed in code
# (MESSAGE_CODES) and only edited. Developers may also add `custom` messages:
# each has its own name (its code is made from it), the values its template uses (CUSTOM_VARIABLES) and,
# to be sent automatically, the workflow stage it goes out on
# (CandidateSms::StageMessage); a custom message nothing was sent with yet can
# be deleted.
class SmsTemplate < ApplicationRecord
  MESSAGE_CODES = (['otp'] + CandidateSmsDelivery::MESSAGE_CODES).freeze
  # What a custom message's template may use: the system fills them in.
  CUSTOM_VARIABLES = %w[name country].freeze
  # A custom message is a fixed text, uses the candidate's name, or uses the name and country.
  CUSTOM_VARIABLE_SETS = [[], %w[name], %w[name country]].freeze
  CODE_FORMAT = /\A[a-z0-9_]+\z/
  # Turning the OTP off would lock every candidate out of the app.
  ALWAYS_ENABLED = %w[otp].freeze
  # The values each message sends to its template, which must use these names.
  # A message not listed sends only the candidate's `name`. The client's
  # approved templates for registered, fee_pending, qvc_appointment,
  # ticket_and_flight_details and ticket_handover are fixed text, so they send
  # no values.
  VARIABLES = {
    'otp' => %w[code minutes],
    'registered' => [],
    'documents_submitted' => [],
    'visa_issued' => %w[country],
    'ticket_and_flight_details' => [],
    'ticket_handover' => [],
    'document_rejected' => %w[name document],
    'medical_appointment' => %w[name date],
    'fee_pending' => [],
    'qvc_appointment' => [],
    'protection_call' => %w[name date],
    'flight_details' => %w[name airline flight sector date time],
    'medical_appointment_changed' => %w[name date],
    'qvc_appointment_changed' => %w[name date],
    'flight_details_changed' => %w[name date time]
  }.freeze
  TEMPLATE_ID_FORMAT = /\A[0-9]{1,20}\z/

  belongs_to :updated_by, class_name: 'User', optional: true

  before_validation :normalize_template_ids
  before_validation :assign_code_from_name, if: -> { custom? && new_record? && message_code.blank? }
  before_validation :normalize_custom_fields, if: :custom?

  validates :message_code, uniqueness: true
  validates :message_code, inclusion: { in: MESSAGE_CODES }, unless: :custom?
  validates :message_code, format: { with: CODE_FORMAT }, exclusion: { in: MESSAGE_CODES }, length: { maximum: 50 },
                           if: :custom?
  validates :name_en, presence: true, length: { maximum: 120 }, if: :custom?
  validates :name_ur, length: { maximum: 120 }, if: :custom?
  validate :custom_variables_supported
  validate :workflow_stage_known
  validate :automatic_custom_message_has_stage
  validates :template_id_en, :template_id_ur, format: { with: TEMPLATE_ID_FORMAT }, allow_nil: true
  validates :enabled, inclusion: { in: [true, false] }
  validates :enabled, inclusion: { in: [true] }, if: :always_enabled?

  # A message without a row has nothing set up yet; it is not switched off.
  def self.enabled?(message_code)
    !exists?(message_code: message_code.to_s, enabled: false)
  end

  def self.find_for(message_code)
    find_by(message_code: message_code.to_s)
  end

  # Built-in messages in the order they reach a candidate, then custom ones in the order they were added.
  def self.ordered(templates)
    templates.sort_by { |template| [MESSAGE_CODES.index(template.message_code) || MESSAGE_CODES.size, template.id] }
  end

  def self.variables_for(message_code)
    code = message_code.to_s
    return VARIABLES.fetch(code, %w[name]) if MESSAGE_CODES.include?(code)

    find_for(code)&.custom_variables || %w[name]
  end

  # A built-in message, or a custom one that exists.
  def self.known?(message_code)
    code = message_code.to_s
    MESSAGE_CODES.include?(code) || exists?(message_code: code, custom: true)
  end

  # The template id set for a locale ('en' or 'ur'), or nil.
  def template_id_for(locale) = locale.to_s == 'ur' ? template_id_ur : template_id_en

  def always_enabled? = ALWAYS_ENABLED.include?(message_code)

  # A custom message's name in the given language, English when it has no Urdu one
  # (nil for a built-in message, which the apps name themselves).
  def custom_name(locale = I18n.locale)
    return unless custom?

    (name_ur if locale.to_s == 'ur') || name_en
  end

  def variables = custom? ? custom_variables : self.class.variables_for(message_code)

  private

  def assign_code_from_name = self.message_code = CustomCode.new(name_en).available_code

  def normalize_template_ids
    self.template_id_en = template_id_en.to_s.strip.presence
    self.template_id_ur = template_id_ur.to_s.strip.presence
  end

  def normalize_custom_fields
    self.message_code = message_code.to_s.strip.downcase
    self.workflow_stage_code = workflow_stage_code.to_s.strip.downcase.presence
    normalize_custom_names_and_values
  end

  def normalize_custom_names_and_values
    %i[name_en name_ur].each { |field| self[field] = self[field].to_s.squish.presence }
    self.custom_variables = ordered_custom_variables
  end

  # Lowercased and unique, in CUSTOM_VARIABLES order (country after name); unknown values last.
  def ordered_custom_variables
    values = Array(custom_variables).map { |value| value.to_s.strip.downcase }.compact_blank.uniq
    values.sort_by { |value| CUSTOM_VARIABLES.index(value) || CUSTOM_VARIABLES.size }
  end

  def custom_variables_supported
    return if custom_variables.empty? || (custom? && CUSTOM_VARIABLE_SETS.include?(custom_variables))

    errors.add(:custom_variables, :inclusion)
  end

  def workflow_stage_known
    return if workflow_stage_code.blank?
    return errors.add(:workflow_stage_code, :inclusion) unless custom?

    errors.add(:workflow_stage_code, :inclusion) unless WorkflowStage.exists?(code: workflow_stage_code, active: true)
  end

  # "Send automatically" needs a stage to send on.
  def automatic_custom_message_has_stage
    errors.add(:workflow_stage_code, :blank) if custom? && enabled && workflow_stage_code.blank?
  end
end
