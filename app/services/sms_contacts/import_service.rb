# frozen_string_literal: true

module SmsContacts
  # Saves an uploaded contact file (SpreadsheetReader) into the contact book and
  # one group, like adding numbers to a phone and then to a WhatsApp group:
  #
  # - each row is checked (RowChecker); an `invalid` one is reported and skipped;
  # - a number the contact book does not have becomes a new SmsContact; one it
  #   has keeps its single contact, and any name, CNIC, passport or campaign the
  #   file gives replaces what was saved (blank cells change nothing);
  # - every valid number joins the group (keeping its other groups).
  #
  # The upload is saved as an SmsContactImport with its row-by-row report, and
  # audited (who uploaded, into which group, how many rows).
  class ImportService < ApplicationService
    PROFILE_FIELDS = %i[full_name cnic passport_number campaign_name].freeze

    def initialize(actor:, file:, group_id: nil, group_name: nil, request_id: nil)
      @actor = actor
      @file = file
      @group_id = group_id
      @group_name = group_name
      @request_id = request_id
    end

    def call
      rows = RowChecker.call(rows: SpreadsheetReader.call(file: @file))
      SmsContactImport.transaction do
        group = GroupResolver.call(actor: @actor, group_id: @group_id, group_name: @group_name)
        contacts, new_count = save_contacts!(rows.select { |row| row[:status] == 'valid' })
        add_to_group!(group, contacts.values)
        import = create_import!(group, rows, contacts, new_count)
        audit!(import)
        import
      end
    end

    private

    # { mobile_number => SmsContact } for every valid row, and how many were new.
    def save_contacts!(rows)
      return [{}, 0] if rows.empty?

      numbers = rows.pluck(:mobile_number)
      known, unknown = rows.partition { |row| existing_numbers(numbers).include?(row[:mobile_number]) }
      insert_new!(unknown)
      contacts = SmsContact.where(mobile_number: numbers).index_by(&:mobile_number)
      update_existing!(known, contacts)
      [contacts, unknown.size]
    end

    def existing_numbers(numbers)
      @existing_numbers ||= SmsContact.where(mobile_number: numbers).pluck(:mobile_number).to_set
    end

    def insert_new!(rows)
      return if rows.empty?

      now = Time.current
      records = rows.map do |row|
        PROFILE_FIELDS.index_with { nil }.merge(row[:profile]).merge(
          public_id: SecureRandom.uuid, mobile_number: row[:mobile_number], created_by_id: @actor.id,
          created_at: now, updated_at: now
        )
      end
      SmsContact.insert_all(records, unique_by: :mobile_number) # rubocop:disable Rails/SkipsModelValidations
    end

    # The file's values replace the saved ones; blank cells keep what was saved.
    def update_existing!(rows, contacts)
      rows.each do |row|
        contact = contacts.fetch(row[:mobile_number])
        changes = row[:profile].reject { |field, value| contact.public_send(field) == value }
        contact.update!(changes) if changes.any?
      end
    end

    def add_to_group!(group, contacts)
      return if contacts.empty?

      now = Time.current
      rows = contacts.map do |contact|
        { sms_contact_id: contact.id, sms_contact_group_id: group.id, created_at: now, updated_at: now }
      end
      SmsContactGroupMembership.insert_all(rows, unique_by: :index_sms_contact_memberships_unique) # rubocop:disable Rails/SkipsModelValidations
      group.touch # rubocop:disable Rails/SkipsModelValidations
    end

    def create_import!(group, rows, contacts, new_count)
      valid = rows.count { |row| row[:status] == 'valid' }
      import = SmsContactImport.create!(
        created_by: @actor, sms_contact_group: group, group_name: group.name,
        source_filename: File.basename(@file.original_filename.to_s),
        total_rows: rows.size, valid_rows: valid, invalid_rows: rows.size - valid, new_contacts: new_count
      )
      insert_report!(import, rows, contacts)
      import
    end

    def insert_report!(import, rows, contacts)
      now = Time.current
      records = rows.map do |row|
        { sms_contact_import_id: import.id, sms_contact_id: (if row[:status] == 'valid'
                                                               contacts[row[:mobile_number]]&.id
                                                             end),
          row_number: row[:row_number], mobile_number: row[:mobile_number], full_name: row[:profile][:full_name],
          status: row[:status], error_code: row[:error_code], created_at: now, updated_at: now }
      end
      SmsContactImportRow.insert_all!(records) # rubocop:disable Rails/SkipsModelValidations
    end

    def audit!(import)
      AuditEvent.create!(
        actor: @actor, entity_type: 'SmsContactImport', entity_id: import.id, action_code: 'sms_contacts_imported',
        request_id: @request_id, occurred_at: Time.current,
        metadata: { sms_contact_import_public_id: import.public_id,
                    sms_contact_group_public_id: import.sms_contact_group&.public_id, total_rows: import.total_rows,
                    valid_rows: import.valid_rows, invalid_rows: import.invalid_rows,
                    new_contact_count: import.new_contacts }
      )
    end
  end
end
