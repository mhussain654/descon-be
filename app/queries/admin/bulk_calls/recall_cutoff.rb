# frozen_string_literal: true

module Admin
  module BulkCalls
    # The day a bulk call's "call again" counts from (`called_before`, a date in
    # Pakistan time, default today): anyone last called before its start is due
    # again. Today or earlier; anything else is an invalid parameter.
    class RecallCutoff
      TIME_ZONE = 'Asia/Karachi'

      attr_reader :date

      def initialize(raw)
        today = Time.current.in_time_zone(TIME_ZONE).to_date
        @date = raw.to_s.strip.empty? ? today : Date.iso8601(raw.to_s.strip)
        raise InvalidQueryParameterError.new(field: 'called_before') if @date > today
      rescue Date::Error
        raise InvalidQueryParameterError.new(field: 'called_before')
      end

      # The start of that day, as the time calls are compared with.
      def time = @date.in_time_zone(TIME_ZONE).beginning_of_day
    end
  end
end
