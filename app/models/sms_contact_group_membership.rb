# frozen_string_literal: true

# A contact's place in a group (a contact can be in many groups, once each).
class SmsContactGroupMembership < ApplicationRecord
  belongs_to :sms_contact, inverse_of: :memberships
  belongs_to :sms_contact_group, inverse_of: :memberships

  validates :sms_contact_id, uniqueness: { scope: :sms_contact_group_id }
end
