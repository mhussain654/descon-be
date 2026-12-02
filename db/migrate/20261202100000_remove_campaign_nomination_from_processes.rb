# frozen_string_literal: true

# Campaign Nomination leaves every current flow (client decision, Dec 2026):
# candidates are selected into a campaign before they enrol, so approved
# documents now stop at Verified and the medical comes next.
#
# Deploys only migrate (seeds run once, on a new database), so this publishes
# the new process versions here and moves every candidate onto them, keeping
# their place -- anyone at Campaign Nomination goes back to Verified. Both
# steps are idempotent. A new, empty database has no processes yet: its seeds
# publish the new versions directly, so there is nothing to do.
class RemoveCampaignNominationFromProcesses < ActiveRecord::Migration[8.1]
  def up
    return unless MobilizationProcess.exists?

    MobilizationProcesses::Seeder.call
    moved = MobilizationProcesses::MoveToCurrentProcessService.call
    say "#{moved.size} candidate assignment(s) moved to the current process version."
  end

  # Published versions are immutable and the moves are audited; there is nothing to undo safely.
  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
