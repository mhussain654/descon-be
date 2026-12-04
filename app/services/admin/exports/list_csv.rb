# frozen_string_literal: true

require 'csv'

module Admin
  module Exports
    # An admin list as a CSV file for staff: the given (already filtered and
    # sorted) records, one row each, for every match rather than one page.
    # Opened mostly in Excel, so the file is UTF-8 with a byte order mark (Urdu
    # names). Subclasses name their COLUMNS, load a batch of rows for some ids
    # (`rows_for`, in that order) and give one row's `cells`, in column order.
    class ListCsv < ApplicationService
      BYTE_ORDER_MARK = "\uFEFF"
      BATCH_SIZE = 500
      # Departures, payments and calls happen in Pakistan, so times are written in its time zone.
      TIME_ZONE = 'Asia/Karachi'

      PAKISTANI_MOBILE_FORMAT = /\A\+92(3\d{2})(\d{7})\z/

      Result = Data.define(:content, :row_count)

      def initialize(scope:)
        super()
        @scope = scope
      end

      def call
        # Without the list's eager loading: `pluck` would turn it into a join and
        # repeat a record once per association row.
        ids = @scope.except(:includes).pluck(:id)
        content = CSV.generate(row_sep: "\r\n") do |csv|
          csv << headers
          ids.each_slice(BATCH_SIZE) { |batch| append_rows(csv, batch) }
        end
        Result.new(content: BYTE_ORDER_MARK + content, row_count: ids.size)
      end

      private

      def headers
        self.class::COLUMNS.map { |column| I18n.t("#{headers_scope}.#{column}") }
      end

      def headers_scope = 'api.list_export.headers'

      # Loaded in batches so a large list is never held as records all at once.
      def append_rows(csv, ids)
        rows_for(ids).each { |row| csv << ::Admin::Reports::FormulaInjectionGuard.sanitize_row(cells(row)) }
      end

      def rows_for(ids) = raise(NotImplementedError)
      def cells(row) = raise(NotImplementedError)

      # Written as 0300-1234567, which Excel keeps as text: not a number, and not the
      # "+..." it would run as a formula.
      def local_mobile_number(number)
        number.to_s.sub(PAKISTANI_MOBILE_FORMAT, '0\1-\2')
      end

      def in_order_of(records, ids) = records.index_by(&:id).values_at(*ids).compact

      # A status or type code as the words staff see; an unknown code is written as it is.
      def label(group, code)
        return if code.blank?

        I18n.t("api.list_export.values.#{group}.#{code}", default: code.to_s)
      end

      # Takes a time or an ISO 8601 string, as the list serializers give them.
      def local_time(value)
        return if value.blank?

        time = value.is_a?(String) ? Time.iso8601(value) : value
        time.in_time_zone(TIME_ZONE).strftime('%d-%m-%Y %H:%M')
      end

      def local_date(value)
        return if value.blank?

        (value.is_a?(String) ? Date.iso8601(value) : value).strftime('%d-%m-%Y')
      end
    end
  end
end
