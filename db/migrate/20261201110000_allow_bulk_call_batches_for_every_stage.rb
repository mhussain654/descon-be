# frozen_string_literal: true

# A bulk call can now cover every workflow stage at once (no stage filter):
# its workflow_stage_code is then empty.
class AllowBulkCallBatchesForEveryStage < ActiveRecord::Migration[8.1]
  def change
    change_column_null :bulk_call_batches, :workflow_stage_code, true
  end
end
