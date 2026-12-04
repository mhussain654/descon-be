# frozen_string_literal: true

# One person in the Contact SMS contact book: not a candidate, kept like a
# phone's contact -- one per mobile number (normalized to +92...), whichever
# uploads it came from -- with the optional name, CNIC, passport number and
# campaign those uploads gave. A contact can be in no group, one or many.
class SmsContact < ApplicationRecord
  # A Pakistani mobile number as PhoneNumbers::Normalizer writes it: +92 3XX XXXXXXX.
  MOBILE_NUMBER_FORMAT = /\A\+923\d{9}\z/

  belongs_to :created_by, class_name: 'User'
  has_many :memberships, class_name: 'SmsContactGroupMembership', dependent: :destroy, inverse_of: :sms_contact
  has_many :groups, through: :memberships, source: :sms_contact_group
  # Kept when the contact is removed, so batch counts and upload reports stay true.
  has_many :deliveries, class_name: 'SmsContactDelivery', dependent: :nullify, inverse_of: :sms_contact
  has_many :import_rows, class_name: 'SmsContactImportRow', dependent: :nullify, inverse_of: :sms_contact

  before_validation :assign_public_id, on: :create

  validates :public_id, presence: true, uniqueness: true
  validates :mobile_number, presence: true, uniqueness: true, format: { with: MOBILE_NUMBER_FORMAT }

  private

  def assign_public_id
    self.public_id ||= SecureRandom.uuid
  end
end
