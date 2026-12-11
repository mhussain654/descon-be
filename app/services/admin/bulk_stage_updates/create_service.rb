# frozen_string_literal: true

module Admin
  module BulkStageUpdates
    # Records a bulk stage update for the ticked candidates (Choice) and queues
    # it (RunJob). Every ticked candidate gets an item, even one the preview
    # said would be skipped: the job checks each again and records why.
    # Audited with the stages and the count, never the candidates' details.
    class CreateService < ApplicationService
      def initialize(actor:, campaign:, choice:, request_id:)
        @actor = actor
        @campaign = campaign
        @choice = choice
        @request_id = request_id
      end

      def call
        @choice.validate!
        batch = BulkStageUpdate.transaction do
          create_batch!.tap do |created|
            create_items!(created)
            record_audit!(created)
          end
        end
        RunJob.perform_later(batch.id)
        batch
      end

      private

      def create_batch!
        BulkStageUpdate.create!(
          created_by: @actor, campaign: @campaign, from_stage_code: @choice.from_stage_code,
          to_stage_code: @choice.to_stage_code, evidence: @choice.evidence, note: @choice.note,
          candidate_count: @choice.candidates.size, request_id: @request_id
        )
      end

      # At most one page of candidates, so one insert each is fine.
      def create_items!(batch)
        @choice.candidates.each.with_index(1) do |candidate, position|
          batch.items.create!(candidate:, candidate_assignment: candidate.current_assignment, position:)
        end
      end

      def record_audit!(batch)
        AuditEvent.create!(
          actor: @actor, entity_type: 'BulkStageUpdate', entity_id: batch.id,
          action_code: 'bulk_stage_update_requested', request_id: @request_id, occurred_at: Time.current,
          metadata: batch.slice(:from_stage_code, :to_stage_code, :candidate_count)
        )
      end
    end
  end
end
