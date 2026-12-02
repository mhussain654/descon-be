# frozen_string_literal: true

module MobilizationProcesses
  # Moves every candidate assignment still on an earlier version of its
  # process onto the current version of the same process, keeping its place:
  # the same stage in the new version, or -- for a stage the new version no
  # longer has (Campaign Nomination) -- the nearest earlier stage it does have
  # (Verified). Unlike RestartOnCurrentProcessService, progress is kept, so it
  # is safe with real candidates. Stage histories stay as they were (they keep
  # their own process reference) and each move is audited. An assignment
  # already on the current version, or on a different process (say the common
  # one, while its country now has its own), is left alone, so running it
  # again changes nothing. Returns the assignments it moved.
  class MoveToCurrentProcessService < ApplicationService
    ACTION_CODE = 'candidate_mobilization_process_updated'

    def call
      CandidateAssignment.includes(:candidate, :country, mobilization_process: { stages: :workflow_stage })
                         .find_each.filter_map do |assignment|
        current = current_process_for(assignment.country)
        next unless movable?(assignment, current)

        move!(assignment, current)
      end
    end

    private

    def current_process_for(country)
      @current_processes ||= {}
      @current_processes[country&.id] ||= MobilizationProcess.includes(stages: :workflow_stage).resolve_for(country)
    end

    def movable?(assignment, current)
      current.present? && assignment.mobilization_process_id != current.id &&
        assignment.mobilization_process.code == current.code
    end

    # The assignment's current stage in `current`, else the nearest earlier stage of its old process that
    # `current` has, else the first stage.
    def target_stage(assignment, current)
      reached_stages(assignment).reverse_each do |stage|
        match = current.stages.find { |candidate| candidate.workflow_stage_id == stage.workflow_stage_id }
        return match if match
      end
      current.first_stage
    end

    # The old process's stages up to and including the assignment's current one.
    def reached_stages(assignment)
      old_stages = assignment.mobilization_process.stages
      place = old_stages.index { |stage| stage.id == assignment.current_mobilization_process_stage_id }
      place ? old_stages.first(place + 1) : []
    end

    def move!(assignment, current)
      previous = assignment.mobilization_process
      from_stage = assignment.current_workflow_stage.code
      stage = target_stage(assignment, current)

      CandidateAssignment.transaction do
        assignment.update!(mobilization_process: current, current_workflow_stage: stage.workflow_stage,
                           current_mobilization_process_stage: stage)
        assignment.candidate.update!(status_code: stage.code) if from_stage != stage.code
        record_audit!(assignment, previous:, current:, from_stage:)
      end
      assignment
    end

    def record_audit!(assignment, previous:, current:, from_stage:)
      AuditEvent.create!(
        candidate: assignment.candidate, candidate_assignment: assignment, entity_type: 'CandidateAssignment',
        entity_id: assignment.id, action_code: ACTION_CODE, occurred_at: Time.current,
        metadata: { candidate_assignment_public_id: assignment.public_id,
                    from_process_code: "#{previous.code} v#{previous.version}",
                    to_process_code: "#{current.code} v#{current.version}",
                    from_stage_code: from_stage, to_stage_code: assignment.current_workflow_stage.code }
      )
    end
  end
end
