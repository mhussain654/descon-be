# frozen_string_literal: true

module Admin
  module BulkStageUpdates
    # What the confirm popup shows before anything moves: how many of the
    # ticked candidates will move and why any will be skipped, the values set
    # for all of them, and what follows -- for a Fit medical result, the move
    # on to the fee stage and the voucher each candidate is sent, with its
    # amount (the default, and anyone whose own fee differs), and how many stay
    # behind because their documents are not verified yet. Changes nothing.
    #
    # Each ticked candidate (at most one page) is checked against the same
    # prerequisites as their move, so this runs a few queries per candidate.
    class PreviewService < ApplicationService
      FEE_STAGE_CODE = ::CandidateWorkflows::FeeStageOpener::FEE_STAGE_CODE
      # Outcomes that keep the candidate at the stage they are moved into.
      STAYING_OUTCOMES = { 'medical_outcome_code' => %w[unfit], 'qvc_outcome_code' => %w[rejected re_medical] }.freeze

      def initialize(choice:)
        @choice = choice
      end

      def call
        {
          from_stage: stage_json(@choice.from_stage), to_stage: stage_json(@choice.to_stage, @choice.action_type),
          evidence: @choice.evidence, note: @choice.note
        }.merge(counts, stays_at_stage: stays_at_stage?, then_moves_to:, fee_voucher:)
      end

      private

      def counts
        { candidate_count: @choice.candidates.size, movable_count: movable.size,
          skipped: skip_reasons.tally.map { |reason, count| { reason:, count: } } }
      end

      def checks
        @checks ||= @choice.candidates.map { |candidate| [candidate, skip_reason(candidate)] }
      end

      def movable = checks.filter_map { |candidate, reason| candidate if reason.nil? }

      def skip_reasons = checks.filter_map(&:last)

      def skip_reason(candidate)
        candidate.hold_reason || blocking_reason(candidate) || mobilization_date_reason(candidate)
      end

      def blocking_reason(candidate)
        result = ::CandidateWorkflows::PrerequisiteValidator.new(
          candidate:, assignment: candidate.current_assignment, destination_stage: @choice.to_stage,
          evidence: @choice.evidence
        ).call
        result.allowed ? nil : result.blocking_reasons.first
      end

      # MobilizeService refuses a mobilized date before the flight's.
      def mobilization_date_reason(candidate)
        return unless @choice.action_type == 'mobilization'

        flight = candidate.current_assignment.candidate_flight_detail
        return 'flight_details_required' if flight.nil?

        'flight_mobilization_date_invalid' if Date.iso8601(@choice.evidence['mobilized_on']) <
                                              flight.flight_departure_at.to_date
      end

      def stays_at_stage?
        STAYING_OUTCOMES.any? { |field, outcomes| outcomes.include?(@choice.evidence[field]) }
      end

      # The fee stage, when it comes straight after the stage they enter: a
      # candidate whose documents and bank account are verified is moved on to
      # it at once (FeeStageOpener) and sent a voucher; anyone else stays at the
      # stage they enter until they are.
      def then_moves_to
        fee_ready.empty? ? [] : [stage_json(fee_stage)]
      end

      def fee_stage = @fee_stage ||= WorkflowStage.find_by!(code: FEE_STAGE_CODE)

      def fee_bound
        return [] if stays_at_stage?

        @fee_bound ||= movable.select do |candidate|
          process = candidate.current_assignment.mobilization_process
          process.next_stage_after(process.stage_with_code(@choice.to_stage.code))&.workflow_stage_id == fee_stage.id
        end
      end

      def fee_ready
        @fee_ready ||= fee_bound.select do |candidate|
          ::CandidateWorkflows::TransitionService.transition_prerequisite_result(
            candidate:, assignment: candidate.current_assignment, destination_stage: fee_stage
          ).allowed
        end
      end

      def fee_voucher
        return if fee_bound.empty?

        { candidate_count: fee_ready.size, not_ready_count: fee_bound.size - fee_ready.size }
          .merge(default_amounts, own_fee_candidates:)
      end

      def default_amounts
        setting = OnboardingFeeSetting.current
        { fee_amount: money(setting.amount), kuickpay_fee: money(setting.kuickpay_voucher_fee),
          voucher_amount: money(setting.amount + setting.kuickpay_voucher_fee) }
      end

      def own_fee_candidates
        amounts = ::Payments::FeeResolver.amounts_by_assignment(fee_ready.map(&:current_assignment))
        fee_ready.filter_map do |candidate|
          amount = amounts.fetch(candidate.current_assignment.id)
          next unless amount[:own_fee]

          { id: candidate.public_id, full_name: candidate.full_name, voucher_amount: money(amount[:voucher_amount]) }
        end
      end

      def stage_json(stage, action_type = nil)
        { code: stage.code, name: Stages.stage_name(stage), action_type: }.compact
      end

      def money(value) = format('%.2f', value)
    end
  end
end
