# frozen_string_literal: true

module Admin
  module BulkStageUpdates
    # The stages the page's Stage filter offers: every stage that comes straight
    # before one the page moves candidates into, in any process (including
    # earlier versions candidates are still on), in catalog order. Retired
    # stages (Campaign nomination) are never offered: no current process has
    # them, and nobody is moved out of them in bulk. With a `country` (the
    # working campaign's), only that country's processes count.
    class FromStages < ApplicationService
      def initialize(country: nil)
        @country = country
      end

      def call
        processes = @country ? MobilizationProcess.for_country(@country) : MobilizationProcess.all
        codes = processes.includes(stages: :workflow_stage).flat_map { |process| preceding_codes(process) }
        WorkflowStage.where(code: codes.uniq - WorkflowStage::RETIRED_CODES).order(:position).map do |stage|
          { code: stage.code, name: stage.name_for }
        end
      end

      private

      def preceding_codes(process)
        process.stages.sort_by(&:position).each_cons(2).filter_map do |current, following|
          current.workflow_stage.code if Stages.action_type?(following.action_type)
        end
      end
    end
  end
end
