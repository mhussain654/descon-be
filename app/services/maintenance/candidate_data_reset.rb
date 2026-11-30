# frozen_string_literal: true

module Maintenance
  # Removes every candidate and everything that belongs to them -- assignments,
  # documents and their files, submissions and OCR results, payments and
  # reconciliations, visa/medical/QVC/protection/flight records, stage and
  # workflow history, sign-in codes and sessions, SMS deliveries,
  # communications, AI calls and bulk call batches, imports -- plus the audit
  # entries about them. Unlike PrelaunchDataReset it keeps every staff account
  # (and their sessions), campaigns, the rest of the audit log and all
  # configuration. Database rows are deleted in one transaction; the files of
  # the deleted records are purged from storage after it commits. Run
  # `db:seed` afterwards to recreate the store reviewer candidate.
  class CandidateDataReset
    class NotAllowedError < StandardError
    end

    CONFIRMATION = 'DELETE-ALL-CANDIDATES'

    # The candidate tables of the pre-launch reset, without the staff sign-in
    # tables, the audit log (only its candidate entries go) and idempotency
    # keys (short-lived; staff replays stay valid).
    PURGED_TABLES = (PrelaunchDataReset::PURGED_TABLES -
                     %w[audit_events idempotency_keys authentication_events sessions refresh_tokens]).freeze

    Summary = Data.define(:table_counts, :audit_event_count, :attachment_count)

    def self.preview = new.preview

    def self.call(confirmation:) = new.call(confirmation:)

    # What a run would delete. Changes nothing.
    def preview
      Summary.new(table_counts: ordered_tables.index_with { |table| row_count(table) },
                  audit_event_count: candidate_audit_events.count, attachment_count: purged_attachments.count)
    end

    def call(confirmation:)
      raise NotAllowedError, "Type #{CONFIRMATION} to confirm." unless confirmation == CONFIRMATION

      summary = preview
      blob_ids = purged_attachments.pluck(:blob_id)
      ActiveRecord::Base.transaction { delete_candidate_data! }
      ActiveStorage::Blob.where(id: blob_ids).where.missing(:attachments).find_each(&:purge)
      summary
    end

    # Purged tables, children first.
    def ordered_tables = @ordered_tables ||= PurgedTableOrder.new(PURGED_TABLES).ordered

    # Kept tables that still point at a purged one besides the audit log's
    # candidate columns (whose rows are deleted first): must be none.
    def kept_tables_referencing_purged
      PurgedTableOrder.new(PURGED_TABLES).outside_references -
        %w[audit_events.candidate_id audit_events.candidate_assignment_id]
    end

    private

    def connection = ActiveRecord::Base.connection

    def row_count(table) = connection.select_value("SELECT COUNT(*) FROM #{connection.quote_table_name(table)}").to_i

    def delete_candidate_data!
      candidate_audit_events.delete_all
      purged_attachments.delete_all
      ordered_tables.each { |table| connection.execute("DELETE FROM #{connection.quote_table_name(table)}") }
    end

    # Audit entries about a candidate or about any record of a purged table.
    def candidate_audit_events
      AuditEvent.where.not(candidate_id: nil)
                .or(AuditEvent.where.not(candidate_assignment_id: nil))
                .or(AuditEvent.where(entity_type: purged_entity_types))
    end

    def purged_entity_types
      AuditEvent.distinct.pluck(:entity_type).select do |type|
        PURGED_TABLES.include?(type.safe_constantize.try(:table_name))
      end
    end

    def purged_attachments
      ActiveStorage::Attachment.where(record_type: PrelaunchDataReset::PURGED_ATTACHMENT_RECORD_TYPES)
    end
  end
end
