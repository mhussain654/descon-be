# frozen_string_literal: true

# Two-step document approval (docs/document-approval-plan.md): who marked a
# document ready for approval and when, the App Settings switch that turns the
# step on (off until a developer does), and the permission codes of the
# Campaigns, Candidate import and Document approval modules, which nothing
# checked before. Those modules and everyone's levels on them already exist.
class AddDocumentApproval < ActiveRecord::Migration[8.1]
  PERMISSION_CODES = %w[create_campaigns view_candidate_imports import_candidates approve_candidate_documents].freeze

  def up
    add_column :app_feature_settings, :document_approval_enabled, :boolean, null: false, default: false
    add_column :candidate_documents, :checked_at, :datetime
    add_reference :candidate_documents, :checked_by, foreign_key: { to_table: :users }
    add_check_constraint :candidate_documents, '(checked_at IS NULL) = (checked_by_id IS NULL)',
                         name: 'candidate_documents_checked_consistency'
    insert_permissions
  end

  def down
    permission_ids = "SELECT id FROM permissions WHERE code IN (#{quoted_codes})"
    execute "DELETE FROM role_permissions WHERE permission_id IN (#{permission_ids})"
    execute "DELETE FROM permissions WHERE code IN (#{quoted_codes})"
    remove_check_constraint :candidate_documents, name: 'candidate_documents_checked_consistency'
    remove_reference :candidate_documents, :checked_by, foreign_key: { to_table: :users }
    remove_column :candidate_documents, :checked_at
    remove_column :app_feature_settings, :document_approval_enabled
  end

  private

  def quoted_codes = PERMISSION_CODES.map { |code| connection.quote(code) }.join(', ')

  def insert_permissions
    values = PERMISSION_CODES.map { |code| "(#{connection.quote(code)}, TRUE, TRUE, NOW(), NOW())" }.join(', ')
    execute <<~SQL.squish
      INSERT INTO permissions (code, system_defined, active, created_at, updated_at)
      VALUES #{values}
      ON CONFLICT (code) DO NOTHING
    SQL
  end
end
