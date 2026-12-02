# frozen_string_literal: true

namespace :mobilization_processes do
  desc 'Restarts every candidate not on their country\'s current mobilization process (a retired version, ' \
       'or the common process when their country has its own) at the first stage of that process ' \
       '(one-off, for the switch to the finalized country flows while only test candidates exist). ' \
       'Their earlier stage progress is not kept. Run after db:seed.'
  task restart_on_current_process: :environment do
    restarted = MobilizationProcesses::RestartOnCurrentProcessService.call
    restarted.each do |assignment|
      puts "#{assignment.public_id}: now on #{assignment.mobilization_process.code} " \
           "v#{assignment.mobilization_process.version} at #{assignment.current_workflow_stage.code}"
    end
    puts "#{restarted.size} candidate assignment(s) restarted."
  end

  desc 'Moves every candidate still on an earlier version of their process onto the current version, keeping ' \
       'their place (a stage the new version no longer has, such as Campaign Nomination, becomes the nearest ' \
       'earlier one, Verified). Safe with real candidates; run after db:seed. The Dec 2026 migration runs it once.'
  task move_to_current_process: :environment do
    moved = MobilizationProcesses::MoveToCurrentProcessService.call
    moved.each do |assignment|
      puts "#{assignment.public_id}: now on #{assignment.mobilization_process.code} " \
           "v#{assignment.mobilization_process.version} at #{assignment.current_workflow_stage.code}"
    end
    puts "#{moved.size} candidate assignment(s) moved."
  end
end
