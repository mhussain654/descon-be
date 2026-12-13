# frozen_string_literal: true

module Admin
  module DocumentApprovals
    # Each mobilization process's stages in order, loaded once for a list.
    class StageCatalog
      Stage = Data.define(:code, :action_type)

      def stages_for(process_id)
        @stages ||= {}
        @stages[process_id] ||= MobilizationProcessStage.where(mobilization_process_id: process_id).order(:position)
                                                        .joins(:workflow_stage)
                                                        .pluck('workflow_stages.code', :action_type)
                                                        .map { |code, action_type| Stage.new(code:, action_type:) }
      end
    end
  end
end
