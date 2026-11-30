# frozen_string_literal: true

# Lets developers add their own SMS (custom rows in sms_templates, each with
# its own name, the values its template uses and the workflow stage it is
# sent on automatically), and give an automatic call block its own name.
# Built-in messages keep their fixed codes; a custom message's code only has
# to be a lowercase code not already taken.
class AddCustomSmsTemplatesAndCallTitles < ActiveRecord::Migration[8.1]
  BUILT_IN_CODES = %w[
    otp registered document_rejected medical_appointment fee_pending medical_unfit qvc_appointment visa_issued
    visa_rejected protection_call ticket_handover flight_details documents_submitted ticket_and_flight_details
    medical_appointment_changed qvc_appointment_changed flight_details_changed
  ].freeze

  def up
    add_custom_message_columns
    replace_message_code_constraints
    change_table :workflow_stage_call_scripts, bulk: true do |t|
      t.string :title_en
      t.string :title_ur
    end
  end

  def add_custom_message_columns
    change_table :sms_templates, bulk: true do |t|
      t.boolean :custom, null: false, default: false
      t.string :name_en
      t.string :name_ur
      t.string :workflow_stage_code
      t.string :custom_variables, array: true, null: false, default: []
    end
  end

  def replace_message_code_constraints
    remove_check_constraint :sms_templates, name: 'sms_templates_message_code_known'
    add_check_constraint :sms_templates, "custom OR message_code IN (#{quoted_codes})",
                         name: 'sms_templates_message_code_known'
    add_check_constraint :sms_templates, "message_code ~ '^[a-z0-9_]+$'", name: 'sms_templates_message_code_format'
    add_check_constraint :sms_templates, 'NOT custom OR (name_en IS NOT NULL AND name_ur IS NOT NULL)',
                         name: 'sms_templates_custom_named'
  end

  def down
    change_table(:workflow_stage_call_scripts, bulk: true) { |t| t.remove :title_en, :title_ur }
    execute 'DELETE FROM sms_templates WHERE custom'
    remove_check_constraint :sms_templates, name: 'sms_templates_custom_named'
    remove_check_constraint :sms_templates, name: 'sms_templates_message_code_format'
    remove_check_constraint :sms_templates, name: 'sms_templates_message_code_known'
    add_check_constraint :sms_templates, "message_code IN (#{quoted_codes})", name: 'sms_templates_message_code_known'
    change_table(:sms_templates, bulk: true) do |t|
      t.remove :custom, :name_en, :name_ur, :workflow_stage_code, :custom_variables
    end
  end

  private

  def quoted_codes = BUILT_IN_CODES.map { |code| connection.quote(code) }.join(', ')
end
