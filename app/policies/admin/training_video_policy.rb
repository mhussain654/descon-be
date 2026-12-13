# frozen_string_literal: true

module Admin
  # Training videos, their own access module: `edit_training_videos` (write)
  # sees the list and edits titles, descriptions and the order;
  # `manage_training_settings` (manage) also uploads, publishes and deletes.
  class TrainingVideoPolicy < ApplicationPolicy
    def index? = permission_granted?('edit_training_videos')
    def update? = index?
    def create? = permission_granted?('manage_training_settings')
    def publish? = create?
    def destroy? = create?

    class Scope < Scope
      def resolve
        return scope.none unless permission_granted?('edit_training_videos')

        scope.all
      end
    end
  end
end
