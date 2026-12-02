# frozen_string_literal: true

module SmsContacts
  # The group an upload goes into: an existing group by its id, or one named in
  # the request -- created if no group has that name yet (any case), otherwise
  # that group. One of the two is required.
  class GroupResolver < ApplicationService
    def initialize(actor:, group_id:, group_name:)
      @actor = actor
      @group_id = group_id.to_s.presence
      @group_name = group_name.to_s.squish.presence
    end

    def call
      return existing_group! if @group_id
      raise missing_group! if @group_name.blank?

      SmsContactGroup.where('lower(name) = ?', @group_name.downcase).first ||
        SmsContactGroup.create!(name: @group_name, created_by: @actor)
    rescue ActiveRecord::RecordNotUnique
      SmsContactGroup.where('lower(name) = ?', @group_name.downcase).first!
    end

    private

    def existing_group!
      SmsContactGroup.find_by(public_id: @group_id) ||
        raise(ValidationError.new(field: 'sms_contact_import.group_id',
                                  message: I18n.t('api.sms_contacts.errors.group_not_found')))
    end

    def missing_group!
      ValidationError.new(field: 'sms_contact_import.group_name',
                          message: I18n.t('api.sms_contacts.errors.group_required'))
    end
  end
end
