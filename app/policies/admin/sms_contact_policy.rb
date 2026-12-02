# frozen_string_literal: true

module Admin
  # Contact SMS: the contact book, its groups, uploads and texting -- all the
  # developer-only `send_contact_sms` permission, since one click texts hundreds
  # of people who never signed up to the app.
  class SmsContactPolicy < ApplicationPolicy
    %i[index? create? update? destroy? rows? templates?].each { |action| define_method(action) { allowed? } }

    private

    def allowed? = permission_granted?('send_contact_sms')

    class Scope < Scope
      def resolve
        return scope.none unless permission_granted?('send_contact_sms')

        scope.all
      end
    end
  end
end
