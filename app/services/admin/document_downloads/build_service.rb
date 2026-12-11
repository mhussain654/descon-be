# frozen_string_literal: true

module Admin
  module DocumentDownloads
    # Builds a queued download's ZIP, counting candidates done as it goes so
    # the page can show progress, and keeps it for KEPT_FOR. A failure marks
    # the download failed and is raised again, so it shows in the job logs.
    class BuildService < ApplicationService
      def initialize(download:)
        @download = download
      end

      def call
        return unless @download.status == 'queued'

        @download.update!(status: 'building', started_at: Time.current)
        Tempfile.create(%w[documents .zip], binmode: true) { |file| build(file.path) }
      rescue StandardError
        @download.update!(status: 'failed', completed_at: Time.current)
        raise
      end

      private

      def build(path)
        processed = 0
        file_count = writer.write(path) { @download.update!(processed_count: processed += 1) }
        File.open(path, 'rb') do |io|
          @download.archive.attach(io:, filename: @download.archive_filename, content_type: 'application/zip')
        end
        finish!(file_count, File.size(path))
      end

      def finish!(file_count, byte_size)
        now = Time.current
        @download.update!(status: 'ready', file_count:, byte_size:, completed_at: now,
                          expires_at: now + CandidateDocumentDownload::KEPT_FOR)
      end

      def writer
        ArchiveWriter.new(candidates:, document_set: @download.document_set,
                          document_type_codes: @download.document_type_codes)
      end

      # In the order they were listed; anyone since removed is left out.
      def candidates
        found = Candidate.where(id: @download.candidate_ids).includes(:candidate_assignments).index_by(&:id)
        found.values_at(*@download.candidate_ids).compact
      end
    end
  end
end
