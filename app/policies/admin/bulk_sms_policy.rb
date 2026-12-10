# frozen_string_literal: true

module Admin
  # Bulk SMS: listing who can be sent a message, starting a batch and reading
  # batch results -- all the developer-only `send_bulk_sms` permission, since
  # one click texts hundreds of candidates.
  class BulkSmsPolicy < ApplicationPolicy
    def index? = bulk_sms_allowed?
    def show? = bulk_sms_allowed?
    def create? = bulk_sms_allowed?
    def candidates? = bulk_sms_allowed?
    def templates? = bulk_sms_allowed?

    private

    def bulk_sms_allowed? = permission_granted?('send_bulk_sms')

    class Scope < Scope
      def resolve
        return scope.none unless permission_granted?('send_bulk_sms')

        data_scope.own_records(scope.all, owner: :created_by)
      end
    end
  end
end
