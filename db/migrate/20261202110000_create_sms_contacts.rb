# frozen_string_literal: true

# Contact SMS (developers only), part 1: a contact book of people who are not
# candidates, kept like a phone's -- one contact per mobile number -- and
# grouped like WhatsApp groups, so a developer can text a group, several
# groups, or anyone matching a filter.
#
# - sms_contacts: one person per mobile number (+92...), with the optional
#   name, CNIC, passport number and campaign the uploads gave.
# - sms_contact_groups: named groups; a contact can be in none, one or many
#   (sms_contact_group_memberships).
#
# Also adds the developer-only `send_contact_sms` permission. Uploads and the
# SMS themselves are CreateSmsContactImportsAndDeliveries.
class CreateSmsContacts < ActiveRecord::Migration[8.1]
  PERMISSION = 'send_contact_sms'

  def up
    create_contacts
    create_groups
    create_memberships
    add_permission
  end

  def down
    drop_table :sms_contact_group_memberships
    drop_table :sms_contact_groups
    drop_table :sms_contacts
    execute <<~SQL.squish
      DELETE FROM role_permissions
      WHERE permission_id IN (SELECT id FROM permissions WHERE code = #{connection.quote(PERMISSION)})
    SQL
    execute "DELETE FROM permissions WHERE code = #{connection.quote(PERMISSION)}"
  end

  private

  def create_contacts
    create_table :sms_contacts do |t|
      t.string :public_id, null: false, index: { unique: true }
      t.string :mobile_number, null: false, index: { unique: true }
      t.string :full_name
      t.string :cnic
      t.string :passport_number
      t.string :campaign_name, index: true
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      t.timestamps
    end
  end

  def create_groups
    create_table :sms_contact_groups do |t|
      t.string :public_id, null: false, index: { unique: true }
      t.string :name, null: false
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      t.timestamps
    end
    add_index :sms_contact_groups, 'lower(name)', unique: true, name: 'index_sms_contact_groups_on_lower_name'
  end

  def create_memberships
    create_table :sms_contact_group_memberships do |t|
      t.references :sms_contact, null: false, foreign_key: true, index: false
      t.references :sms_contact_group, null: false, foreign_key: true
      t.timestamps
    end
    add_index :sms_contact_group_memberships, %i[sms_contact_id sms_contact_group_id],
              unique: true, name: 'index_sms_contact_memberships_unique'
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
