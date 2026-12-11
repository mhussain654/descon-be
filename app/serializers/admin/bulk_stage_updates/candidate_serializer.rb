# frozen_string_literal: true

module Admin
  module BulkStageUpdates
    # One candidate on the Bulk stage update page, with full CNIC, mobile and
    # passport numbers (the admin dashboard masks nothing), their onboarding
    # fee, and whether they can move (`hold_reason` nil) or are held and why.
    class CandidateSerializer
      def initialize(candidate, fees:)
        @candidate = candidate
        @fees = fees
      end

      def as_json(*)
        identity.merge(
          registration_number: assignment.registration_number,
          current_stage: reference(assignment.current_workflow_stage), craft: reference(assignment.craft),
          onboarding_fee: fee(@fees.fetch(assignment.id)),
          movable: @candidate.hold_reason.nil?, hold_reason: @candidate.hold_reason
        )
      end

      private

      def assignment = @assignment ||= @candidate.current_assignment

      def identity
        { id: @candidate.public_id, full_name: @candidate.full_name,
          cnic: ::Candidates::CnicNormalizer.call(@candidate.cnic), mobile_number: @candidate.mobile_number,
          passport_number: @candidate.passport_number }
      end

      def reference(record) = { code: record.code, name: record.name_for }

      def fee(amounts)
        { amount: money(amounts[:fee_amount]), voucher_amount: money(amounts[:voucher_amount]),
          own_fee: amounts[:own_fee] }
      end

      def money(value) = format('%.2f', value)
    end
  end
end
