# frozen_string_literal: true

module Admin
  module BulkCalls
    # SQL for a candidate's call history with one voice (bind :voice; :cutoff
    # where used), against the `current_assignments` join the candidate list
    # query adds. Used by EligibleCandidatesQuery.
    module CallHistorySql
      CALLED_SQL = <<~SQL.squish
        (EXISTS (SELECT 1 FROM candidate_ai_calls c
                 WHERE c.candidate_assignment_id = current_assignments.id AND c.provider_voice_id = :voice)
         OR EXISTS (SELECT 1 FROM bulk_call_batch_items i
                    JOIN bulk_call_batches b ON b.id = i.bulk_call_batch_id
                    WHERE i.candidate_assignment_id = current_assignments.id AND i.status = 'queued'
                      AND b.provider_voice_id = :voice))
      SQL
      NOT_CALLED_SQL = "NOT #{CALLED_SQL}".freeze
      # Called on or after the cutoff, or waiting in a batch: not due again yet.
      CALLED_SINCE_SQL = <<~SQL.squish
        (EXISTS (SELECT 1 FROM candidate_ai_calls c
                 WHERE c.candidate_assignment_id = current_assignments.id AND c.provider_voice_id = :voice
                   AND c.created_at >= :cutoff)
         OR EXISTS (SELECT 1 FROM bulk_call_batch_items i
                    JOIN bulk_call_batches b ON b.id = i.bulk_call_batch_id
                    WHERE i.candidate_assignment_id = current_assignments.id AND i.status = 'queued'
                      AND b.provider_voice_id = :voice))
      SQL
      NOT_CALLED_SINCE_SQL = "NOT #{CALLED_SINCE_SQL}".freeze
      # Never-called first, then the oldest last call: the order every batch takes them in.
      LAST_CALL_ORDER_SQL = <<~SQL.squish
        (SELECT MAX(c.created_at) FROM candidate_ai_calls c
         WHERE c.candidate_assignment_id = current_assignments.id AND c.provider_voice_id = ?) ASC NULLS FIRST
      SQL
    end
  end
end
