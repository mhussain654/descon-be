# frozen_string_literal: true

require 'csv'

module SmsContacts
  # Reads an uploaded contact list -- an Excel workbook (.xlsx, its first sheet)
  # or a CSV file -- into one hash per row, keyed by the column it belongs to
  # (COLUMNS). The first row is the header row. Only `mobile_number` is
  # required; headers are matched loosely (case, spaces and common names such
  # as "Phone" or "Name" are accepted) and any other column is ignored.
  # Rows that are completely empty are skipped. Every problem with the file
  # itself raises a ValidationError on `sms_contact_list.file`.
  class SpreadsheetReader < ApplicationService
    MAX_FILE_BYTES = 5.megabytes
    MAX_ROWS = 5_000
    EXTENSIONS = %w[.xlsx .csv].freeze
    COLUMNS = {
      'mobile_number' => %w[mobile_number mobile mobile_no phone phone_number contact contact_number cell number],
      'full_name' => %w[full_name name candidate_name],
      'cnic' => %w[cnic cnic_number id_card],
      'passport_number' => %w[passport_number passport passport_no],
      'campaign_name' => %w[campaign campaign_name]
    }.freeze
    HEADER_ALIASES = COLUMNS.flat_map { |column, names| names.map { |name| [name, column] } }.to_h.freeze

    BYTE_ORDER_MARK = "\uFEFF"

    Row = Data.define(:row_number, :values)

    def initialize(file:)
      @file = file
    end

    def call
      validate_file!
      rows = read_rows
      header, *data = rows
      columns = header_columns(header)
      raise_error!('mobile_number_column_missing') unless columns.value?('mobile_number')

      data_rows(data, columns)
    end

    private

    def validate_file!
      raise_error!('file_missing') if @file.blank?
      raise_error!('invalid_file_type') unless EXTENSIONS.include?(extension)
      raise_error!('file_too_large') if @file.size.to_i > MAX_FILE_BYTES
    end

    def extension = File.extname(@file.original_filename.to_s).downcase

    def read_rows
      rows = extension == '.xlsx' ? xlsx_rows : csv_rows
      raise_error!('no_rows') if rows.size < 2
      raise_error!('too_many_rows') if rows.size - 1 > MAX_ROWS

      rows
    end

    def xlsx_rows
      sheet = Roo::Excelx.new(@file.path, file_warning: :ignore)
      sheet.default_sheet = sheet.sheets.first
      (1..sheet.last_row.to_i).map { |index| sheet.row(index).map { |cell| cell_text(cell) } }
    rescue StandardError => e
      raise if e.is_a?(ValidationError)

      raise_error!('unreadable_file')
    end

    def csv_rows
      content = File.read(@file.path, mode: 'rb').force_encoding(Encoding::UTF_8).delete_prefix('﻿')
      raise_error!('unreadable_file') unless content.valid_encoding?

      CSV.parse(content).map { |row| row.map { |cell| cell.to_s.strip } }
    rescue CSV::MalformedCSVError
      raise_error!('unreadable_file')
    end

    # Excel keeps a long number such as 03001234567 as a number (3001234567.0); write it back as digits.
    def cell_text(cell)
      case cell
      when Float then cell == cell.floor ? cell.to_i.to_s : cell.to_s
      when nil then ''
      else cell.to_s.strip
      end
    end

    # Column index -> column name, for the headers this import knows.
    def header_columns(header)
      header.each_with_index.with_object({}) do |(name, index), columns|
        column = HEADER_ALIASES[name.to_s.strip.downcase.gsub(/[^a-z0-9]+/, '_').delete_prefix('_').delete_suffix('_')]
        columns[index] = column if column && !columns.value?(column)
      end
    end

    # Spreadsheet row numbers (the header is row 1), skipping empty rows.
    def data_rows(data, columns)
      data.each_with_index.filter_map do |cells, index|
        values = columns.to_h { |position, column| [column, cells[position].to_s.strip] }
        Row.new(row_number: index + 2, values:) if values.values.any?(&:present?)
      end
    end

    def raise_error!(key)
      raise ValidationError.new(field: 'sms_contact_import.file', message: I18n.t("api.sms_contacts.errors.#{key}"))
    end
  end
end
