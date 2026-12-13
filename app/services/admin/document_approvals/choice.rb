# frozen_string_literal: true

module Admin
  module DocumentApprovals
    # The candidates and medical appointment sent with "Approve all candidates".
    # The candidates are looked up within the approver's own Ready for approval
    # list, so nobody outside their view, or no longer ready, is approved. The
    # centre, its address and the date are required once anyone moves to a medical
    # appointment, so the candidate is told where and when to go; the time is optional.
    class Choice
      FIELD = 'document_approval'
      # Every country's medical appointment stage takes the same fields.
      MEDICAL_STAGE_CODE = 'medical_pending'
      OPTIONAL_FIELDS = %w[medical_appointment_time].freeze

      attr_reader :evidence

      def self.form_fields
        BulkStageUpdates::Stages.fields_for(MEDICAL_STAGE_CODE).map do |field|
          field.merge(required: OPTIONAL_FIELDS.exclude?(field[:name]))
        end
      end

      def initialize(scope:, params:)
        @scope = scope
        @candidate_ids = Array(params[:candidate_ids]).map(&:to_s).uniq
        @evidence = normalized(params[:evidence] || {})
      end

      def validate!
        max = DocumentApprovalBatch::MAX_CANDIDATES
        candidate_error!(:too_many, count: max) unless @candidate_ids.size.between?(1, max)
        ::CandidateWorkflows::EvidenceValidator.call(
          destination_stage: WorkflowStage.new(code: MEDICAL_STAGE_CODE), evidence:
        )
        candidate_error!(:nobody) if candidates.empty?
        validate_appointment! if books_appointment?
      end

      def books_appointment?
        catalog = StageCatalog.new
        candidates.any? { |candidate| Assessment.new(candidate, catalog:).books_appointment? }
      end

      def candidates
        @candidates ||= ReadyQuery.new(scope: @scope).page(limit: DocumentApprovalBatch::MAX_CANDIDATES,
                                                           public_ids: @candidate_ids,
                                                           preloads: [:current_workflow_stage])
      end

      private

      def normalized(evidence)
        evidence.to_h.to_h { |name, value| [name.to_s, value.is_a?(String) ? value.strip.presence : value] }.compact
      end

      def validate_appointment!
        missing = self.class.form_fields.select { |field| field[:required] }.pluck(:name) - evidence.keys
        return if missing.empty?

        raise ValidationError.new(field: "#{FIELD}.evidence.#{missing.first}",
                                  message: I18n.t('api.errors.document_approval_appointment_required'))
      end

      def candidate_error!(key, **)
        raise ValidationError.new(field: "#{FIELD}.candidate_ids",
                                  message: I18n.t("api.errors.document_approval_#{key}", **))
      end
    end
  end
end
