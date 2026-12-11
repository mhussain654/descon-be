# frozen_string_literal: true

module Admin
  module BulkStageUpdates
    # Which next stages the Bulk stage update page moves candidates into, and the
    # form for each: the same fields as a single move (StageRequirements), with
    # the defaults filled in. A stage qualifies when what staff enter is the same
    # for the whole group (a date, a centre, an outcome); visa decisions,
    # e-number receipt and flight details need a file or a value per candidate,
    # so they stay on the candidate page (docs/bulk-stage-update-plan.md).
    module Stages
      # By the action that moves a candidate into the stage, as clients pick
      # forms (::MobilizationProcesses::Definitions::ACTION_TYPES), so every
      # process's medical and QVC stages are covered whatever their code.
      ACTION_TYPES = %w[
        medical_appointment medical_outcome qvc_appointment qvc_outcome e_number_request biometric_completion
        visa_case_preparation visa_case_submission protection_call protection_appearance ticket_handover
        mobilization
      ].freeze

      # Optional per-candidate values left out of the shared form.
      LEFT_OUT_FIELDS = %w[ticket_reference].freeze

      # The outcomes offered in bulk: "not required" is a per-candidate decision.
      ENUM_VALUES = { 'medical_outcome_code' => %w[fit unfit] }.freeze

      # Date fields that record something done on the day of the move; they
      # start at today. Appointment dates come from settings or are left empty.
      TODAY_FIELDS = %w[
        medical_result_date biometric_completed_on protection_call_on appeared_for_protection_on
        ticket_handed_over_on mobilized_on
      ].freeze

      DEFAULT_VALUES = { 'medical_outcome_code' => 'fit' }.freeze

      # Stages the page calls by another stage's name: candidates move into
      # Qatar's "Medical completed and fit" whether the result picked is fit or
      # unfit, so the page names the move "Medical completed".
      NAMED_AS = { 'medical_fit' => 'medical_completed' }.freeze

      module_function

      def action_type?(action_type) = ACTION_TYPES.include?(action_type.to_s)

      # The stage's name on the page (NAMED_AS), else its own name.
      def stage_name(stage)
        named_as = NAMED_AS[stage.code]
        named_as ? ::WorkflowStage.new(code: named_as).default_name_for : stage.name_for
      end

      def stage_codes
        ::MobilizationProcesses::Definitions::ACTION_TYPES.select { |_, type| action_type?(type) }.keys
      end

      def allowed_stage_code?(code) = stage_codes.include?(code.to_s)

      # Every field of the form for the stage, with its default if it has one.
      def fields_for(stage_code)
        defaults = defaults_for(stage_code)
        ::CandidateWorkflows::StageRequirements.fields_for(stage_code).filter_map do |field|
          next if LEFT_OUT_FIELDS.include?(field[:name])

          field = field.merge(values: ENUM_VALUES[field[:name]]) if ENUM_VALUES.key?(field[:name])
          default = defaults[field[:name]]
          default.nil? ? field : field.merge(default:)
        end
      end

      def field_names_for(stage_code) = fields_for(stage_code).pluck(:name)

      def defaults_for(stage_code)
        today = CandidateFlightDetail.pakistan_today.iso8601
        TODAY_FIELDS.index_with { today }
                    .merge(DEFAULT_VALUES)
                    .merge(MedicalAppointmentSetting.current.evidence_defaults)
                    .merge(qvc_defaults)
                    .slice(*::CandidateWorkflows::StageRequirements.allowed_fields_for(stage_code))
      end

      def qvc_defaults
        setting = QvcAppointmentSetting.current
        { 'qvc_center_name' => setting.center_name, 'qvc_center_address' => setting.center_address,
          'qvc_appointment_time' => setting.appointment_time }.compact
      end
    end
  end
end
