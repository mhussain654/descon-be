# frozen_string_literal: true

# One uploaded Excel/CSV file of contacts (SmsContacts::ImportService): which
# group its numbers went into (`group_name` stays if the group is deleted), its row counts (`new_contacts`: numbers the
# contact book did not have yet) and, in `rows`, its row-by-row report.
class SmsContactImport < ApplicationRecord
  belongs_to :created_by, class_name: 'User'
  belongs_to :sms_contact_group, optional: true, inverse_of: :imports
  has_many :rows, class_name: 'SmsContactImportRow', dependent: :delete_all, inverse_of: :sms_contact_import

  before_validation :assign_public_id, on: :create

  validates :public_id, presence: true, uniqueness: true
  validates :source_filename, :group_name, presence: true
  validates :total_rows, :valid_rows, :invalid_rows, :new_contacts,
            numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  private

  def assign_public_id
    self.public_id ||= SecureRandom.uuid
  end
end
