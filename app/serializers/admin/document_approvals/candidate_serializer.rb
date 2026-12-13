# frozen_string_literal: true

module Admin
  module DocumentApprovals
    # One row of the Ready for approval list.
    class CandidateSerializer
      def initialize(candidate)
        @candidate = candidate
        @assessment = Assessment.new(candidate)
      end

      def as_json(*)
        { id: @candidate.public_id, full_name: @candidate.full_name }.merge(placement, review)
      end

      private

      def assignment = @assessment.assignment

      def placement
        {
          registration_number: assignment.registration_number, campaign:,
          country: reference(assignment.country), craft: reference(assignment.craft),
          current_stage: reference(assignment.current_workflow_stage)
        }
      end

      def campaign
        record = assignment.campaign
        record && { id: record.public_id, name: record.name }
      end

      def review
        documents = @assessment.required_documents
        {
          checked_count: documents.size, waiting_count: documents.count(&:awaiting_approval?),
          checked_by: checkers(documents),
          ready_at: @candidate.ready_at.utc.iso8601,
          bank_detail_status: @assessment.bank_detail&.status_code || 'missing'
        }
      end

      def checkers(documents)
        [*documents, @assessment.bank_detail].compact.filter_map(&:checked_by).uniq
                                             .map { |user| ::Users::ActorReference.call(user) }
      end

      def reference(record) = { code: record.code, name: record.name_for }
    end
  end
end
