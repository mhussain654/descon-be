# frozen_string_literal: true

# Bulk SMS. A developer picks a send.pk message and any candidate filters and
# sends it to the next few matching candidates as one `bulk_sms_batches` row.
# Each candidate's SMS is an ordinary candidate_sms_deliveries row linked to the
# batch, sent one at a time a few seconds apart (send.pk has no bulk API).
# `sends_until` is when the batch's last SMS is due, so the next batch queues
# behind it instead of doubling the send rate.
#
# Also adds the developer-only `send_bulk_sms` permission and grants it to the
# developer role, so existing databases get it without re-running the seeds.
class CreateBulkSmsBatches < ActiveRecord::Migration[8.1]
  PERMISSION = 'send_bulk_sms'

  def up
    create_batches
    add_reference :candidate_sms_deliveries, :bulk_sms_batch, foreign_key: true
    add_permission
  end

  def down
    remove_reference :candidate_sms_deliveries, :bulk_sms_batch, foreign_key: true
    drop_table :bulk_sms_batches
    execute <<~SQL.squish
      DELETE FROM role_permissions
      WHERE permission_id IN (SELECT id FROM permissions WHERE code = #{connection.quote(PERMISSION)})
    SQL
    execute "DELETE FROM permissions WHERE code = #{connection.quote(PERMISSION)}"
  end

  private

  # The message code and name are snapshots, so a later edit of the template does not rewrite history.
  def create_batches
    create_table :bulk_sms_batches do |t|
      define_batch_columns(t)
      t.timestamps
    end
    add_index :bulk_sms_batches, :public_id, unique: true
    add_index :bulk_sms_batches, :created_at
    add_check_constraint :bulk_sms_batches, 'requested_limit > 0 AND selected_count > 0 AND send_interval_seconds > 0',
                         name: 'bulk_sms_batches_counts_positive'
  end

  def define_batch_columns(table)
    table.string :public_id, null: false
    table.references :created_by, null: false, foreign_key: { to_table: :users }
    table.string :message_code, null: false
    table.string :message_name
    table.string :workflow_stage_code
    table.jsonb :filters, null: false, default: {}
    table.integer :requested_limit, null: false
    table.integer :selected_count, null: false
    table.integer :send_interval_seconds, null: false
    table.datetime :sends_until, null: false
  end

  def add_permission
    execute <<~SQL.squish
      INSERT INTO permissions (code, system_defined, active, created_at, updated_at)
      VALUES (#{connection.quote(PERMISSION)}, TRUE, TRUE, NOW(), NOW())
      ON CONFLICT (code) DO NOTHING
    SQL
    grant_to_developer
  end

  def grant_to_developer
    execute <<~SQL.squish
      INSERT INTO role_permissions (role_id, permission_id, created_at, updated_at)
      SELECT roles.id, permissions.id, NOW(), NOW()
      FROM roles CROSS JOIN permissions
      WHERE roles.code = 'developer' AND permissions.code = #{connection.quote(PERMISSION)}
      ON CONFLICT (role_id, permission_id) DO NOTHING
    SQL
  end
end
