# frozen_string_literal: true

module Admin
  module WorkflowStageCallScripts
    class WorkflowStageCallScriptSerializer
      # `title_en`/`title_ur`: the block's own name (nil: show the stage's name).
      COPIED_ATTRIBUTES = %w[workflow_stage_code title_en title_ur announcement_en announcement_ur voice_id
                             active].freeze

      def initialize(script)
        @script = script
      end

      def as_json(*)
        @script.slice(*COPIED_ATTRIBUTES).symbolize_keys.merge(
          updated_by: serialized_updated_by,
          updated_at: @script.updated_at.utc.iso8601
        )
      end

      private

      def serialized_updated_by
        actor = @script.updated_by
        return nil if actor.blank?

        { id: actor.public_id, role: actor.role }
      end
    end
  end
end
