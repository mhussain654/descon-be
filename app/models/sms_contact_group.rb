# frozen_string_literal: true

# A named group of Contact SMS contacts, like a WhatsApp group: a contact can
# be in many groups. Every upload puts its numbers into one group. Deleting a
# group only removes the grouping -- the contacts stay in the contact book.
class SmsContactGroup < ApplicationRecord
  NAME_MAX_LENGTH = 80

  belongs_to :created_by, class_name: 'User'
  has_many :memberships, class_name: 'SmsContactGroupMembership', dependent: :delete_all, inverse_of: :sms_contact_group
  has_many :contacts, through: :memberships, source: :sms_contact
  # An upload keeps its history (and the group's name) when the group is deleted.
  has_many :imports, class_name: 'SmsContactImport', dependent: :nullify, inverse_of: :sms_contact_group

  normalizes :name, with: ->(name) { name.squish }

  before_validation :assign_public_id, on: :create

  validates :public_id, presence: true, uniqueness: true
  validates :name, presence: true, length: { maximum: NAME_MAX_LENGTH }, uniqueness: { case_sensitive: false }

  private

  def assign_public_id
    self.public_id ||= SecureRandom.uuid
  end
end
