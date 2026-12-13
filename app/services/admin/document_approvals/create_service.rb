# frozen_string_literal: true

module Admin
  module DocumentApprovals
    # Records "Approve all candidates" (Choice) and queues it (RunJob). Every
    # candidate gets an item, even one the popup said would be skipped: the job
    # checks each again and records why. Audited with the count only.
    class CreateService < ApplicationService
      def initialize(actor:, campaign:, choice:, request_id:)
        @actor = actor
        @campaign = campaign
        @choice = choice
        @request_id = request_id
      end

      def call
        @choice.validate!
        batch = DocumentApprovalBatch.transaction do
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
        DocumentApprovalBatch.create!(created_by: @actor, campaign: @campaign, evidence: @choice.evidence,
                                      candidate_count: @choice.candidates.size, request_id: @request_id)
      end

      def create_items!(batch)
        rows = @choice.candidates.map.with_index(1) do |candidate, position|
          { candidate_id: candidate.id, candidate_assignment_id: candidate.current_assignment.id, position: }
        end
        batch.items.insert_all!(rows) # rubocop:disable Rails/SkipsModelValidations -- the rows are built complete here
      end

      def record_audit!(batch)
        AuditEvent.create!(
          actor: @actor, entity_type: 'DocumentApprovalBatch', entity_id: batch.id,
          action_code: 'document_approval_batch_requested', request_id: @request_id, occurred_at: Time.current,
          metadata: batch.slice(:candidate_count)
        )
      end
    end
  end
end
