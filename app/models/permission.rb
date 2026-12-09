# frozen_string_literal: true

# A single granular access right (e.g. manage_candidates, view_payments) that can be granted
# to staff roles. System-defined permissions are seeded and protected from being renamed or deleted.
class Permission < ApplicationRecord
  include HasLocalizedName

  SYSTEM_PERMISSIONS = [
    { code: 'manage_staff_users' },
    { code: 'manage_roles_permissions' },
    { code: 'manage_candidates' },
    { code: 'manage_candidate_assignments' },
    { code: 'manage_candidate_documents' },
    { code: 'manage_workflow' },
    { code: 'manage_payments' },
    { code: 'manage_communications' },
    { code: 'view_candidates' },
    { code: 'view_candidate_assignments' },
    { code: 'view_candidate_documents' },
    { code: 'view_workflow' },
    { code: 'view_payments' },
    { code: 'view_communications' },
    { code: 'view_audit_events' },
    { code: 'view_admin_dashboard' },
    { code: 'view_mps_dashboard' },
    { code: 'view_management_dashboard' },
    { code: 'view_reports' },
    { code: 'manage_backups' },
    { code: 'trigger_ai_calls' },
    { code: 'send_candidate_sms' },
    { code: 'manage_ai_call_scripts' },
    { code: 'manage_ai_call_settings' },
    { code: 'manage_training_settings' },
    { code: 'manage_support_settings' },
    { code: 'manage_app_settings' },
    { code: 'access_communications_menu' },
    { code: 'correct_workflow_details' },
    { code: 'view_job_logs' },
    { code: 'record_manual_payment' },
    { code: 'view_uploaded_documents' },
    { code: 'manage_reference_data' },
    { code: 'view_authentication_logs' },
    { code: 'send_candidate_otp' },
    { code: 'edit_candidate_cnic' },
    { code: 'send_bulk_sms' },
    { code: 'send_contact_sms' },
    { code: 'manage_app_notifications' },
    { code: 'manage_app_notification_settings' },
    { code: 'download_candidate_documents' },
    { code: 'delete_candidate_document_zips' }
  ].freeze

  # The developer role's by default (seeds and migrations grant them to it
  # alone); a developer may also give any of them to another role on the
  # Roles screen (Admin::RolePermissions::UpdateService). They are: the App Settings feature switches, the
  # automated call limits, and setting up calls (bulk call types, automatic
  # calls), and correcting a candidate's recorded medical appointment, QVC
  # appointment or flight details, and reading the background job logs
  # (runs, failures and why), and marking a candidate's fee paid by hand when
  # KuickPay took the money but the system never heard about it, and viewing
  # the documents a candidate uploaded before submitting them (support checks;
  # view only), and managing reference data (countries, projects, crafts, role
  # permissions, document checklists, workflow stage names), and reading who
  # signed in and when (staff logins, candidate OTPs and app use), and sending
  # a candidate a new sign-in code from the candidate page (the code is shown
  # to the developer once, to read out when the SMS is late), and correcting a
  # candidate's CNIC (their login identifier), and sending one SMS to many
  # candidates at once (the Bulk SMS page), and reading the audit log (who
  # changed what, old and new values), and Contact SMS (uploading a spreadsheet
  # of people who are not candidates and texting them), and the app
  # Notifications page (the bell switch and messages sent to the app), and
  # downloading many candidates' documents as one ZIP (Download documents), and
  # deleting such a ZIP at once, which is permanent. The
  # communications log and placing bulk calls are open to staff.
  DEVELOPER_ONLY_PERMISSIONS = %w[
    manage_app_settings access_communications_menu manage_ai_call_settings correct_workflow_details
    view_job_logs record_manual_payment view_uploaded_documents manage_reference_data
    view_authentication_logs send_candidate_otp edit_candidate_cnic send_bulk_sms view_audit_events
    send_contact_sms manage_app_notifications manage_app_notification_settings download_candidate_documents
    delete_candidate_document_zips
  ].freeze

  has_many :role_permissions, dependent: :destroy
  has_many :roles, through: :role_permissions

  validates :code, presence: true, uniqueness: true, format: { with: /\A[a-z0-9_]+\z/ }
  validates :active, :system_defined, inclusion: { in: [true, false] }
  validate :protect_system_definition_changes, on: :update

  before_destroy :prevent_system_destroy

  # The I18n key prefix under which this model's translated names are looked up.
  def self.i18n_name_scope
    'reference_data.permissions'
  end

  private

  # Callback: blocks deletion of any permission that is marked as system-defined in the database.
  def prevent_system_destroy
    return unless system_defined_in_database

    errors.add(:base, :invalid)
    throw :abort
  end

  # Blocks changes to the code or system_defined flag on a permission that is system-defined.
  def protect_system_definition_changes
    return unless system_defined_in_database

    restricted_fields = %w[code system_defined]
    return unless changes_to_save.keys.intersect?(restricted_fields)

    errors.add(:base, :invalid)
  end
end
