# frozen_string_literal: true

module Admin
  module DocumentDownloads
    # One ZIP (or one part of a request): its progress, size and when it stops being available.
    class DownloadSerializer
      def initialize(download)
        @download = download
      end

      def as_json(*)
        {
          id: @download.public_id, status: @download.current_status, document_set: @download.document_set,
          candidate_set: @download.candidate_set, group_id: @download.group_id, part_number: @download.part_number,
          part_count: @download.part_count, filter_codes: @download.filter_codes,
          requested_by: ::Users::ActorReference.call(@download.requested_by)
        }.merge(counts, times)
      end

      private

      def counts
        {
          candidate_count: @download.candidate_count, processed_count: @download.processed_count,
          file_count: @download.file_count, byte_size: @download.byte_size,
          estimated_byte_size: @download.estimated_byte_size
        }
      end

      def times
        { created_at: iso(@download.created_at), started_at: iso(@download.started_at),
          completed_at: iso(@download.completed_at), expires_at: iso(@download.expires_at) }
      end

      def iso(time) = time&.utc&.iso8601
    end
  end
end
