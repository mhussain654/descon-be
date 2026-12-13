# frozen_string_literal: true

# One area of the staff app that access is granted on, at one of the levels in
# Access::Level (e.g. Documents at write). Each module offers only the levels
# that make sense for it: the audit log is read-only, communication history
# can never be deleted. System modules are seeded and keep their code; a
# developer may change their order, levels and whether they are in use.
class AccessModule < ApplicationRecord
  include HasLocalizedName

  # The default level for each tier role, from the agreed access grid
  # (docs/staff-access-control-plan.md, revised 2026-12-10). Developers hold the highest level
  # every module offers. A level a module does not offer counts as the next
  # lower one it does.
  SYSTEM_MODULES = [
    { code: 'dashboard', allowed_levels: %w[read manage],
      defaults: { super_user: 'manage', business_unit_admin: 'read', executive: 'read' } },
    { code: 'campaigns', allowed_levels: %w[read write delete manage],
      defaults: { super_user: 'manage', business_unit_admin: 'write', executive: 'read' } },
    { code: 'staff_users', allowed_levels: %w[read write manage],
      defaults: { super_user: 'manage', business_unit_admin: 'read' } },
    # Setting a new password for somebody else. Developer-only until a developer
    # hands it on; it also takes staff_users at write, which reaches the person.
    { code: 'staff_passwords', allowed_levels: %w[write], defaults: {} },
    { code: 'team_assignments', allowed_levels: %w[read write manage],
      defaults: { super_user: 'manage', business_unit_admin: 'write' } },
    { code: 'candidates', allowed_levels: %w[read write delete manage],
      defaults: { super_user: 'manage', business_unit_admin: 'write', executive: 'write' } },
    { code: 'candidate_import', allowed_levels: %w[read write manage],
      defaults: { super_user: 'manage', business_unit_admin: 'write' } },
    { code: 'identity_fields', allowed_levels: %w[read write manage],
      defaults: { super_user: 'manage', business_unit_admin: 'write', executive: 'read' } },
    { code: 'workflow_status', allowed_levels: %w[read write manage],
      defaults: { super_user: 'manage', business_unit_admin: 'write', executive: 'write' } },
    # Moving many candidates at one stage to their next stage at once: read
    # sees the page and its history, write runs a batch. Developer-only until a
    # developer hands it on.
    { code: 'bulk_stage_updates', allowed_levels: %w[read write], defaults: {} },
    { code: 'workflow_corrections', allowed_levels: %w[read write manage],
      defaults: { super_user: 'manage' } },
    { code: 'documents', allowed_levels: %w[read write manage],
      defaults: { super_user: 'manage', business_unit_admin: 'write', executive: 'write' } },
    { code: 'document_approval', allowed_levels: %w[read write manage],
      defaults: { super_user: 'manage', business_unit_admin: 'write' } },
    # "Approve N candidates" on the Ready for approval list. Super User only at
    # first; it can be handed to Business Unit Admins later.
    { code: 'bulk_document_approval', allowed_levels: %w[write], defaults: { super_user: 'write' } },
    { code: 'bulk_downloads', allowed_levels: %w[read write delete manage],
      defaults: { super_user: 'manage', business_unit_admin: 'write' } },
    { code: 'payments', allowed_levels: %w[read write manage],
      defaults: { super_user: 'manage', business_unit_admin: 'read' } },
    { code: 'calls_and_sms', allowed_levels: %w[write manage], defaults: {} },
    { code: 'bulk_communications', allowed_levels: %w[read write manage],
      defaults: { super_user: 'manage', business_unit_admin: 'write' } },
    # Texting the contact book: people who never signed up to the app.
    { code: 'contact_sms', allowed_levels: %w[write manage],
      defaults: { business_unit_admin: 'write' } },
    # App notifications: sending announcements (write) and the notification switches (manage).
    { code: 'global_announcements', allowed_levels: %w[read write manage], defaults: {} },
    { code: 'communication_history', allowed_levels: %w[read write manage],
      defaults: { super_user: 'manage', business_unit_admin: 'write', executive: 'write' } },
    { code: 'reports', allowed_levels: %w[read manage],
      defaults: { super_user: 'manage', business_unit_admin: 'read', executive: 'read' } },
    { code: 'audit_log', allowed_levels: %w[read],
      defaults: { business_unit_admin: 'read' } },
    { code: 'settings', allowed_levels: %w[read write manage],
      defaults: { super_user: 'manage' } },
    # Training videos: write edits the title, description and order; manage also
    # uploads, publishes and deletes.
    { code: 'training_videos', allowed_levels: %w[write manage],
      defaults: { super_user: 'manage' } },
    { code: 'reference_data', allowed_levels: %w[read write delete manage], defaults: {} },
    { code: 'system_logs', allowed_levels: %w[read manage], defaults: {} },
    # Browsing and downloading database backups: read is all there is.
    { code: 'backups', allowed_levels: %w[read],
      defaults: { super_user: 'read' } },
    # Feature switches, call limits, bulk and automatic call settings and
    # staff-sent sign-in codes: the developer's unless a developer hands them on.
    { code: 'developer_tools', allowed_levels: %w[manage], defaults: {} }
  ].freeze

  has_many :role_module_levels, dependent: :restrict_with_exception
  has_many :user_module_levels, dependent: :restrict_with_exception

  scope :active, -> { where(active: true) }

  validates :code, presence: true, uniqueness: true, format: { with: /\A[a-z0-9_]+\z/ }
  validates :position, numericality: { only_integer: true }
  validates :active, :system_defined, inclusion: { in: [true, false] }
  validate :allowed_levels_are_grantable
  validate :protect_system_code, on: :update

  before_destroy :prevent_system_destroy

  def self.i18n_name_scope = 'reference_data.access_modules'

  def allows?(level) = allowed_levels.include?(level.to_s)

  private

  def allowed_levels_are_grantable
    return if allowed_levels.present? && (allowed_levels - Access::Level::GRANTABLE).empty?

    errors.add(:allowed_levels, :inclusion)
  end

  def protect_system_code
    return unless system_defined_in_database
    return unless changes_to_save.keys.intersect?(%w[code system_defined])

    errors.add(:base, :invalid)
  end

  def prevent_system_destroy
    return unless system_defined_in_database

    errors.add(:base, :invalid)
    throw :abort
  end
end
