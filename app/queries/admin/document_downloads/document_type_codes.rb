# frozen_string_literal: true

module Admin
  module DocumentDownloads
    # The document types a ZIP is narrowed to, as given in a request: a list of
    # DocumentType codes, each known, sorted and without repeats. Nothing given
    # (or an empty list) means every type. Anything else is refused as `field`.
    class DocumentTypeCodes
      def self.call(raw, field:) = new(raw, field:).call

      def initialize(raw, field:)
        @raw = raw
        @field = field
      end

      def call
        return [] if @raw.blank?
        raise InvalidQueryParameterError.new(field: @field) unless @raw.is_a?(Array) && @raw.all?(String)

        codes = @raw.map { |code| code.strip.downcase }.compact_blank.uniq.sort
        raise InvalidQueryParameterError.new(field: @field) if unknown?(codes)

        codes
      end

      private

      def unknown?(codes) = (codes - DocumentType.where(code: codes).pluck(:code)).any?
    end
  end
end
