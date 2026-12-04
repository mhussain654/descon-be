# frozen_string_literal: true

# A contact can be removed from the book; the SMS already sent to it stay in
# their batch's counts, linked to no contact.
class AllowRemovingSmsContacts < ActiveRecord::Migration[8.1]
  def change
    change_column_null :sms_contact_deliveries, :sms_contact_id, true
  end
end
