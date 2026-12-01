# frozen_string_literal: true

module Admin
  module BulkSms
    # The candidates shown on the bulk SMS page, each with whether they were
    # already sent the chosen message. The SMS for the whole page are loaded in
    # one query, not one per candidate.
    class CandidateRowsSerializer
      def initialize(candidates, message_code:)
        @candidates = candidates.to_a
        @message_code = message_code
      end

      def as_json(*)
        @candidates.map { |candidate| row(candidate) }
      end

      private

      def row(candidate)
        assignment = candidate.current_assignment
        last = deliveries_by_assignment[assignment&.id]&.first
        {
          id: candidate.public_id,
          full_name: candidate.full_name,
          registration_number: assignment&.registration_number,
          mobile_number_masked: PhoneNumbers::Masker.call(candidate.mobile_number),
          sms_state: sms_state(last),
          last_sms: serialized_sms(last)
        }
      end

      def serialized_sms(delivery)
        return nil if delivery.blank?

        { status: delivery.status, created_at: delivery.created_at.utc.iso8601,
          sent_at: delivery.sent_at&.utc&.iso8601 }
      end

      def sms_state(last)
        return 'not_sent' if last.blank?

        last.status == 'pending' ? 'queued' : 'sent'
      end

      def deliveries_by_assignment
        @deliveries_by_assignment ||= begin
          ids = @candidates.filter_map { |candidate| candidate.current_assignment&.id }
          CandidateSmsDelivery.where(candidate_assignment_id: ids, message_code: @message_code,
                                     status: %w[pending sent])
                              .order(created_at: :desc).group_by(&:candidate_assignment_id)
        end
      end
    end
  end
end
