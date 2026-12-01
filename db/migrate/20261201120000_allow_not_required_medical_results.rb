# frozen_string_literal: true

# Staff may skip the medical for a candidate (the client waives it, as it is
# expensive): the result is then recorded as `not_required`, not as fit.
class AllowNotRequiredMedicalResults < ActiveRecord::Migration[8.1]
  NAME = 'candidate_medical_results_outcome_code_values'

  def up
    remove_check_constraint :candidate_medical_results, name: NAME
    add_check_constraint :candidate_medical_results, "outcome_code IN ('fit', 'unfit', 'not_required')", name: NAME
  end

  def down
    execute "UPDATE candidate_medical_results SET outcome_code = 'fit' WHERE outcome_code = 'not_required'"
    remove_check_constraint :candidate_medical_results, name: NAME
    add_check_constraint :candidate_medical_results, "outcome_code IN ('fit', 'unfit')", name: NAME
  end
end
