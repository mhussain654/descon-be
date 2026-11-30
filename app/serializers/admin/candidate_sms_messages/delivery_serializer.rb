# frozen_string_literal: true

module Admin
  module CandidateSmsMessages
    # One SMS in a candidate's history: which message, in which language,
    # whether it went out, and who sent it (nil for an automatic one).
    class DeliverySerializer
      # `custom_names`: message code => name, for the developer-added messages in this history.
      def initialize(delivery, custom_names: {})
        @delivery = delivery
        @custom_names = custom_names
      end

      def as_json(*)
        @delivery.slice(:message_code, :locale, :status, :error_code).symbolize_keys.merge(
          id: @delivery.public_id, name: @custom_names[@delivery.message_code], sent_by:,
          created_at: @delivery.created_at.utc.iso8601, sent_at: @delivery.sent_at&.utc&.iso8601
        )
      end

      private

      def sent_by
        actor = @delivery.sent_by
        actor && { id: actor.public_id, role: actor.role }
      end
    end
  end
end
