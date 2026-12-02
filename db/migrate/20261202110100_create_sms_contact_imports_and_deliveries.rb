# frozen_string_literal: true

# Contact SMS (developers only), part 2 (see CreateSmsContacts):
#
# - sms_contact_imports: one uploaded Excel/CSV file, put into one group (its
#   name kept even if the group is later deleted), with its row counts;
#   sms_contact_import_rows is its row-by-row report (an invalid row keeps why,
#   and never becomes a contact).
# - sms_contact_deliveries: one SMS to one contact, part of a bulk_sms_batches
#   row whose new `audience` is 'contacts', so candidate and contact batches
#   share one queue and never double the send.pk rate.
class CreateSmsContactImportsAndDeliveries < ActiveRecord::Migration[8.1]
  def up
    create_imports
    create_import_rows
    create_deliveries
    add_column :bulk_sms_batches, :audience, :string, null: false, default: 'candidates'
    add_check_constraint :bulk_sms_batches, "audience IN ('candidates', 'contacts')",
                         name: 'bulk_sms_batches_audience_values'
  end

  def down
    remove_check_constraint :bulk_sms_batches, name: 'bulk_sms_batches_audience_values'
    remove_column :bulk_sms_batches, :audience
    drop_table :sms_contact_deliveries
    drop_table :sms_contact_import_rows
    drop_table :sms_contact_imports
  end

  private

  def create_imports
    create_table :sms_contact_imports do |t|
      t.string :public_id, null: false, index: { unique: true }
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      # Cleared when the group is deleted; `group_name` keeps what it was called.
      t.references :sms_contact_group, foreign_key: { on_delete: :nullify }
      t.string :group_name, null: false
      t.string :source_filename, null: false
      %i[total_rows valid_rows invalid_rows new_contacts].each { |column| t.integer column, null: false, default: 0 }
      t.timestamps
    end
    add_index :sms_contact_imports, :created_at
  end

  def create_import_rows
    create_table :sms_contact_import_rows do |t|
      define_import_row_columns(t)
      t.timestamps
    end
    add_index :sms_contact_import_rows, %i[sms_contact_import_id row_number],
              unique: true, name: 'index_sms_contact_import_rows_unique'
    add_check_constraint :sms_contact_import_rows, "status IN ('valid', 'invalid')",
                         name: 'sms_contact_import_rows_status_values'
  end

  def define_import_row_columns(table)
    table.references :sms_contact_import, null: false, foreign_key: true, index: false
    table.references :sms_contact, foreign_key: true
    table.integer :row_number, null: false
    table.string :mobile_number, null: false
    table.string :full_name
    table.string :status, null: false
    table.string :error_code
  end

  def create_deliveries
    create_table :sms_contact_deliveries do |t|
      define_delivery_columns(t)
      t.timestamps
    end
    add_index :sms_contact_deliveries, %i[sms_contact_id message_code]
    add_check_constraint :sms_contact_deliveries, "status IN ('pending', 'sent', 'failed', 'skipped')",
                         name: 'sms_contact_deliveries_status_values'
    add_check_constraint :sms_contact_deliveries, "locale IN ('en', 'ur')", name: 'sms_contact_deliveries_locale_values'
  end

  def define_delivery_columns(table)
    table.string :public_id, null: false, index: { unique: true }
    table.references :sms_contact, null: false, foreign_key: true, index: false
    table.references :bulk_sms_batch, null: false, foreign_key: true
    table.references :sent_by, null: false, foreign_key: { to_table: :users }
    define_delivery_state_columns(table)
  end

  def define_delivery_state_columns(table)
    table.string :message_code, null: false
    table.string :locale, null: false
    table.jsonb :variables, null: false, default: {}
    table.string :status, null: false, default: 'pending', index: true
    table.string :error_code
    table.string :provider_reference
    table.datetime :sent_at
    table.string :dedupe_key, null: false, index: { unique: true }
  end
end
