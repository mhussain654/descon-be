# frozen_string_literal: true

# A staff account (developer, Super User, Business Unit Admin or Executive) that authenticates
# via Devise and acts on candidates, documents, payments, workflow and communications, gated by
# its module levels (Access::EffectiveAccess) and its own invited/active/suspended state.
class User < ApplicationRecord
  NAME_MAX_LENGTH = 100

  devise :database_authenticatable, :recoverable, :lockable, :validatable

  STAFF_STATES = %w[invited active suspended].freeze
  INVITATION_TTL = 72.hours

  belongs_to :staff_role, class_name: 'Role', foreign_key: :role, primary_key: :code, inverse_of: :users, optional: true
  belongs_to :invited_by, class_name: 'User', optional: true
  # The staff member's working campaign; nil means all campaigns (see Admin::CampaignSelection).
  belongs_to :selected_campaign, class_name: 'Campaign', optional: true

  has_one_attached :profile_photo

  # Tiered access (Access::EffectiveAccess): the user's own module levels and
  # the countries or campaigns their data is limited to.
  has_many :module_levels, class_name: 'UserModuleLevel', dependent: :destroy
  has_many :country_scopes, class_name: 'UserCountryScope', dependent: :destroy
  has_many :campaign_scopes, class_name: 'UserCampaignScope', dependent: :destroy

  has_many :sessions, dependent: :destroy
  has_many :created_candidates, class_name: 'Candidate', foreign_key: :created_by_id, inverse_of: :created_by,
                                dependent: :restrict_with_exception
  has_many :created_candidate_assignments, class_name: 'CandidateAssignment', foreign_key: :created_by_id,
                                           inverse_of: :created_by, dependent: :restrict_with_exception

  has_many :uploaded_candidate_documents, class_name: 'CandidateDocument', foreign_key: :uploaded_by_id,
                                          inverse_of: :uploaded_by, dependent: :nullify
  has_many :verified_candidate_bank_details, class_name: 'CandidateBankDetail', foreign_key: :reviewed_by_id,
                                             inverse_of: :reviewed_by, dependent: :nullify
  has_many :verified_candidate_documents, class_name: 'CandidateDocument', foreign_key: :verified_by_id,
                                          inverse_of: :verified_by, dependent: :nullify
  has_many :recorded_payments, class_name: 'Payment', foreign_key: :recorded_by_id, inverse_of: :recorded_by,
                               dependent: :nullify
  has_many :initiated_communications, class_name: 'Communication', foreign_key: :initiated_by_id,
                                      inverse_of: :initiated_by, dependent: :nullify
  # :nullify, not :restrict_with_exception -- CandidateAiCall is a mutable
  # header row, not itself an audit trail (that's CandidateAiCallEvent,
  # which has its own immutable, separately-attributed `actor` reference).
  has_many :triggered_ai_calls, class_name: 'CandidateAiCall', foreign_key: :triggered_by_id,
                                inverse_of: :triggered_by, dependent: :nullify
  has_many :reviewed_ai_calls, class_name: 'CandidateAiCall', foreign_key: :reviewed_by_id,
                               inverse_of: :reviewed_by, dependent: :nullify
  # :restrict_with_exception, not :nullify -- both associations are
  # ImmutableRecord (append-only). :nullify is a bulk UPDATE that never
  # instantiates the child records, so it would silently bypass
  # ImmutableRecord's before_update guard and erase audit-trail attribution.
  has_many :acted_stage_histories, class_name: 'CandidateStageHistory', foreign_key: :actor_id, inverse_of: :actor,
                                   dependent: :restrict_with_exception
  has_many :audit_events, foreign_key: :actor_id, inverse_of: :actor, dependent: :restrict_with_exception
  has_many :candidate_ai_call_events, foreign_key: :actor_id, inverse_of: :actor, dependent: :restrict_with_exception
  has_many :updated_workflow_stage_call_scripts, class_name: 'WorkflowStageCallScript', foreign_key: :updated_by_id,
                                                 inverse_of: :updated_by, dependent: :nullify

  before_validation :assign_public_id, on: :create
  before_validation :normalize_email
  before_validation :normalize_staff_state
  before_validation :synchronize_active_and_staff_state

  validates :active, inclusion: { in: [true, false] }
  validates :public_id, presence: true, uniqueness: true
  validates :email, uniqueness: { case_sensitive: false }
  validates :role, presence: true
  validate :role_names_a_staff_role
  validates :staff_state, presence: true, inclusion: { in: STAFF_STATES }
  validates :name, length: { maximum: NAME_MAX_LENGTH }
  validates :scope_kind, inclusion: { in: Role::SCOPE_KINDS }, allow_nil: true
  # Spaces squeezed; a blank name is no name yet.
  normalizes :name, with: ->(name) { name.squish.presence }

  # Normalizes an email address for comparison/storage: trims whitespace and lowercases it.
  def self.normalize_email_value(email) = email.to_s.strip.downcase

  # Devise hook: on top of the default checks, also requires the staff account to be active
  # (not invited/suspended) before sign-in is allowed.
  def active_for_authentication?
    super && active_staff_account?
  end

  # True if this user holds one of the staff roles.
  def staff? = staff_role.present?

  # True if this user is allowed to act at all: their staff account is active and their
  # assigned staff role is itself active (not disabled by an admin).
  def authorization_active?
    active_staff_account? && active_staff_role?
  end

  # True if this user has been invited but hasn't yet activated their account.
  def invited? = staff_state == 'invited'

  # True if this user's staff account is active.
  def active_staff_account? = staff_state == 'active'

  # True if this user's staff account has been suspended.
  def suspended? = staff_state == 'suspended'

  # What this user can do and where, loaded once per instance (reload clears it).
  def effective_access = @effective_access ||= Access::EffectiveAccess.new(self)

  # True if the user's module levels grant the permission code (Access::PermissionMap).
  def permission?(permission_code)
    module_code, level = Access::PermissionMap.module_level_for(permission_code)
    module_code.present? && effective_access.at_least?(module_code, level)
  end

  # The sorted permission codes the user's module levels grant; none while not authorized.
  def effective_permission_codes = Access::PermissionMap.codes.select { |code| permission?(code) }.sort

  def reload(*)
    @effective_access = nil
    super
  end

  # True if this user has a pending invitation that hasn't expired yet.
  def invitation_active?
    invited? && invitation_token_digest.present? && invitation_expires_at.present? && invitation_expires_at.future?
  end

  def role_level = staff_role&.rank || 0

  # The staff roles this user may see in the staff list and give to others:
  # their own and every role ranked below it.
  def visible_staff_role_codes = Role.codes_up_to_rank(role_level)

  private

  # True if this user has a staff role assigned and that role itself is active.
  def active_staff_role? = staff_role&.active? || false

  # Devise hook: skips the password-required check for invited users who haven't set a
  # password yet, otherwise defers to Devise's default behavior.
  def password_required?
    return false if invited? && encrypted_password.blank?

    super
  end

  # Callback: assigns a public-facing UUID identifier when the user is first created.
  def assign_public_id
    self.public_id ||= SecureRandom.uuid
  end

  # Validation: the role must name an existing staff role. The error stays on
  # role, the field the API takes.
  def role_names_a_staff_role
    errors.add(:role, :inclusion) if role.present? && staff_role.nil?
  end

  # Callback: normalizes the email address before validation.
  def normalize_email
    self.email = self.class.normalize_email_value(email)
  end

  # Callback: normalizes the staff_state string, defaulting to 'active' if blank.
  def normalize_staff_state
    self.staff_state = staff_state.to_s.strip.downcase.presence || 'active'
  end

  # Callback: keeps the `active` boolean and `staff_state` string in sync with each other,
  # preferring whichever one was actually changed on this save.
  def synchronize_active_and_staff_state
    return self.active = active_staff_account? if will_save_change_to_staff_state? || !will_save_change_to_active?

    self.staff_state = active? ? 'active' : 'suspended'
  end
end
