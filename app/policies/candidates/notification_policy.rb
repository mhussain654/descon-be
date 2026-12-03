# frozen_string_literal: true

module Candidates
  # A candidate reads and marks only their own notifications.
  class NotificationPolicy < ApplicationPolicy
    def index? = own_account?
    def read? = own_account?

    private

    def own_account?
      user.present? && user.active_for_authentication? && record == user
    end
  end
end
