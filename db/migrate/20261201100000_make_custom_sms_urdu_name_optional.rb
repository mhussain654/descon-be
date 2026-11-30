# frozen_string_literal: true

# A developer-added SMS now has one name (name_en), shown to staff in both
# languages; the Urdu name is optional. Its code is made from that name.
class MakeCustomSmsUrduNameOptional < ActiveRecord::Migration[8.1]
  def up
    remove_check_constraint :sms_templates, name: 'sms_templates_custom_named'
    add_check_constraint :sms_templates, 'NOT custom OR name_en IS NOT NULL', name: 'sms_templates_custom_named'
  end

  def down
    execute 'UPDATE sms_templates SET name_ur = name_en WHERE custom AND name_ur IS NULL'
    remove_check_constraint :sms_templates, name: 'sms_templates_custom_named'
    add_check_constraint :sms_templates, 'NOT custom OR (name_en IS NOT NULL AND name_ur IS NOT NULL)',
                         name: 'sms_templates_custom_named'
  end
end
