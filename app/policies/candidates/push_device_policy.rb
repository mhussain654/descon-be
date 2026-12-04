# frozen_string_literal: true

module Candidates
  # A candidate registers a phone only for their own account.
  class PushDevicePolicy < ApplicationPolicy
    def update? = user.present? && user.active_for_authentication? && record == user
  end
end
