# frozen_string_literal: true

# Two-step approval covers the bank details too (docs/document-approval-plan.md):
# who marked them ready for approval and when.
class AddChecksToCandidateBankDetails < ActiveRecord::Migration[8.1]
  def change
    add_column :candidate_bank_details, :checked_at, :datetime
    add_reference :candidate_bank_details, :checked_by, foreign_key: { to_table: :users }
    add_check_constraint :candidate_bank_details, '(checked_at IS NULL) = (checked_by_id IS NULL)',
                         name: 'candidate_bank_details_checked_consistency'
  end
end
