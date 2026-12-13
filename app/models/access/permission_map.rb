# frozen_string_literal: true

module Access
  # Each permission code the policies and services check, and the module level
  # that grants it. Codes stay the vocabulary of the code and of the web app
  # (the profile still lists them); who holds a code is decided by module
  # levels, which a developer can change per role or per person.
  #
  # Technical switches that were the developer's alone (feature switches, call
  # limits, bulk and automatic call settings, staff-sent sign-in codes) live on
  # developer_tools, which no tier holds by default.
  module PermissionMap
    LEVEL_BY_CODE = {
      'manage_staff_users' => %w[staff_users write],
      'change_staff_passwords' => %w[staff_passwords write],
      'view_team_access' => %w[team_assignments read],
      'manage_team_access' => %w[team_assignments write],
      'manage_roles_permissions' => %w[staff_users manage],
      'view_candidates' => %w[candidates read],
      'view_candidate_assignments' => %w[candidates read],
      'manage_candidates' => %w[candidates write],
      'manage_candidate_assignments' => %w[candidates write],
      'create_campaigns' => %w[campaigns write],
      'view_candidate_imports' => %w[candidate_import read],
      # Committing an import also needs manage_candidates, which adding each candidate checks.
      'import_candidates' => %w[candidate_import write],
      'edit_candidate_cnic' => %w[identity_fields write],
      'view_workflow' => %w[workflow_status read],
      'manage_workflow' => %w[workflow_status write],
      'view_bulk_stage_updates' => %w[bulk_stage_updates read],
      # Running a batch also needs manage_workflow, which each candidate's move checks.
      'bulk_update_workflow_stage' => %w[bulk_stage_updates write],
      'correct_workflow_details' => %w[workflow_corrections write],
      'view_candidate_documents' => %w[documents read],
      'manage_candidate_documents' => %w[documents write],
      # The final decision on documents and bank details while the App Settings switch
      # `document_approval` is on.
      'approve_candidate_documents' => %w[document_approval write],
      # "Approve N candidates": also needs approve_candidate_documents and manage_workflow.
      'bulk_approve_candidate_documents' => %w[bulk_document_approval write],
      'view_uploaded_documents' => %w[documents manage],
      'download_candidate_documents' => %w[bulk_downloads write],
      'delete_candidate_document_zips' => %w[bulk_downloads delete],
      'view_payments' => %w[payments read],
      'manage_payments' => %w[payments write],
      'record_manual_payment' => %w[payments manage],
      'trigger_ai_calls' => %w[calls_and_sms write],
      'send_candidate_sms' => %w[calls_and_sms write],
      'send_bulk_sms' => %w[bulk_communications write],
      'send_contact_sms' => %w[contact_sms write],
      'manage_app_notifications' => %w[global_announcements write],
      'view_communications' => %w[communication_history read],
      'manage_communications' => %w[communication_history write],
      'view_mps_dashboard' => %w[dashboard read],
      'view_admin_dashboard' => %w[dashboard manage],
      'view_management_dashboard' => %w[dashboard read],
      'view_reports' => %w[reports read],
      'view_audit_events' => %w[audit_log read],
      'edit_training_videos' => %w[training_videos write],
      'manage_training_settings' => %w[training_videos manage],
      'manage_support_settings' => %w[settings write],
      'manage_app_notification_settings' => %w[global_announcements manage],
      'manage_reference_data' => %w[reference_data write],
      'view_job_logs' => %w[system_logs read],
      'view_authentication_logs' => %w[system_logs read],
      'manage_backups' => %w[backups read],
      'manage_app_settings' => %w[developer_tools manage],
      # Tiers, tier defaults, modules and the access rules; the policy also requires the developer tier.
      'manage_access_control' => %w[developer_tools manage],
      'manage_ai_call_settings' => %w[developer_tools manage],
      # Bulk and automatic call settings (call types, stage call scripts).
      'manage_ai_call_scripts' => %w[developer_tools manage],
      'access_communications_menu' => %w[developer_tools manage],
      'send_candidate_otp' => %w[developer_tools manage]
    }.freeze

    module_function

    def codes = LEVEL_BY_CODE.keys

    # [module_code, level] for the code, or nil for a code nothing grants.
    def module_level_for(permission_code) = LEVEL_BY_CODE[permission_code.to_s]
  end
end
