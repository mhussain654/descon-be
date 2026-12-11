# frozen_string_literal: true

module Admin
  module BulkStageUpdates
    # What staff asked for on the Bulk stage update page, for the confirm popup
    # (PreviewService) and the move itself (CreateService) alike: the ticked
    # candidates (at most one page) at `from_stage_code`, to move into
    # `to_stage_code` with one set of values (`evidence`) and an optional note.
    # The ticked candidates are looked up within the page's own list
    # (CandidateQuery), so nobody outside the staff member's view, at another
    # stage, or bound for another next stage is ever moved.
    class Choice
      FIELD = 'bulk_stage_update'
      NOTE_MAX_LENGTH = 1_000

      attr_reader :from_stage_code, :to_stage_code, :candidate_ids, :evidence, :note

      def initialize(scope:, params:)
        @scope = scope
        @from_stage_code = code(params[:from_stage_code])
        @to_stage_code = code(params[:to_stage_code])
        @candidate_ids = Array(params[:candidate_ids]).map(&:to_s).uniq
        @evidence = normalized_evidence(params[:evidence])
        @note = params[:note].to_s.strip.presence
      end

      # Raises the first problem, before anything is looked up or moved.
      def validate!
        validate_stages!
        validate_candidate_ids!
        validate_note!
        validate_evidence!
        raise ValidationError.new(field: "#{FIELD}.candidate_ids", message: message(:nobody)) if candidates.empty?
      end

      def to_stage = @to_stage ||= WorkflowStage.find_by!(code: to_stage_code)

      def from_stage = @from_stage ||= WorkflowStage.find_by!(code: from_stage_code)

      def action_type = ::MobilizationProcesses::Definitions.action_type_for(to_stage_code)

      # The ticked candidates still in the list, in its order, each with `hold_reason`.
      def candidates
        @candidates ||= query.page(offset: 0, limit: BulkStageUpdate::MAX_CANDIDATES, public_ids: candidate_ids,
                                   preload: [])
      end

      private

      def query
        @query ||= CandidateQuery.new(scope: @scope, stage_code: from_stage_code, to_stage_code:)
      end

      def validate_stages!
        unless WorkflowStage.exists?(code: from_stage_code)
          raise InvalidQueryParameterError.new(field: "#{FIELD}.from_stage_code")
        end
        return if Stages.allowed_stage_code?(to_stage_code)

        raise InvalidQueryParameterError.new(field: "#{FIELD}.to_stage_code")
      end

      def validate_candidate_ids!
        return if candidate_ids.size.between?(1, BulkStageUpdate::MAX_CANDIDATES)

        raise ValidationError.new(field: "#{FIELD}.candidate_ids",
                                  message: message(:too_many, count: BulkStageUpdate::MAX_CANDIDATES))
      end

      def validate_note!
        return if note.nil? || note.length <= NOTE_MAX_LENGTH

        raise ValidationError.new(field: "#{FIELD}.note", message: I18n.t('api.errors.validation_failed'))
      end

      # The stage's own rules (StageRequirements), limited to the shared form.
      def validate_evidence!
        validate_evidence_fields!
        ::CandidateWorkflows::EvidenceValidator.call(destination_stage: to_stage, evidence:)
        validate_bulk_values!
      end

      def validate_evidence_fields!
        unexpected = evidence.keys - Stages.field_names_for(to_stage_code)
        evidence_error!(unexpected.first, :field_unexpected) if unexpected.any?

        missing = ::CandidateWorkflows::StageRequirements.required_fields_for(to_stage_code) - evidence.keys
        evidence_error!(missing.first, :field_required) if missing.any?
      end

      def evidence_error!(name, key)
        raise ValidationError.new(field: evidence_field(name), message: message(key))
      end

      def validate_bulk_values!
        Stages::ENUM_VALUES.each do |name, values|
          next if !evidence.key?(name) || values.include?(evidence[name])

          raise ValidationError.new(field: evidence_field(name),
                                    message: I18n.t('api.errors.workflow_transition_evidence_enum_invalid'))
        end
      end

      def normalized_evidence(raw)
        values = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : raw.to_h
        values.each_with_object({}) do |(key, value), normalized|
          normalized[key.to_s] = value.is_a?(String) ? value.strip.presence : value
        end.compact
      end

      def code(value) = value.to_s.strip.downcase

      def evidence_field(name) = "#{FIELD}.evidence.#{name}"

      def message(key, **) = I18n.t("api.errors.bulk_stage_update_#{key}", **)
    end
  end
end
