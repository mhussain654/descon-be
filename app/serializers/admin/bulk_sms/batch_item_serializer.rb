# frozen_string_literal: true

module Admin
  module BulkSms
    # One candidate's SMS in a batch: whether it went out yet and, if not, why.
    class BatchItemSerializer
      def initialize(delivery)
        @delivery = delivery
      end

      def as_json(*)
        candidate = @delivery.candidate
        {
          id: @delivery.public_id,
          candidate: { id: candidate.public_id, full_name: candidate.full_name,
                       mobile_number_masked: PhoneNumbers::Masker.call(candidate.mobile_number) },
          status: @delivery.status,
          error_code: @delivery.error_code,
          locale: @delivery.locale,
          sent_at: @delivery.sent_at&.utc&.iso8601
        }
      end
    end
  end
end
