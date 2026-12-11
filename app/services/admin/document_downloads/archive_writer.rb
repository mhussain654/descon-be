# frozen_string_literal: true

require 'zip'

module Admin
  module DocumentDownloads
    # Writes candidates' documents into a ZIP at `path`: a folder per candidate
    # (FolderName), empty when they have nothing in the set, and a file per
    # uploaded part named after its document, e.g. `Passport - page 1.jpg`.
    # `document_type_codes`, when given, keeps only those document types.
    # Yields after each candidate; returns the file count.
    class ArchiveWriter
      PART_LABELS = { 'front' => 'front', 'back' => 'back', 'page_1' => 'page 1', 'page_2' => 'page 2' }.freeze

      def initialize(candidates:, document_set:, document_type_codes: [])
        @candidates = candidates
        @document_set = document_set
        @document_type_codes = document_type_codes
        @file_count = 0
      end

      def write(path)
        Zip::OutputStream.open(path) do |zip|
          @candidates.each do |candidate|
            add_candidate(zip, candidate)
            yield candidate if block_given?
          end
        end
        @file_count
      end

      private

      def add_candidate(zip, candidate)
        assignment = candidate.current_assignment
        return if assignment.nil?

        folder = FolderName.call(candidate, assignment)
        zip.put_next_entry("#{folder}/")
        add_documents(zip, assignment, folder)
      end

      def add_documents(zip, assignment, folder)
        used = Set.new
        documents(assignment).each do |document|
          document.files.each_with_index do |file, index|
            next unless file.file.attached?

            add_file(zip, unique_path(used, folder, file_name(document, file, index)), file)
          end
        end
      end

      def documents(assignment)
        DocumentScope.call(@document_set, @document_type_codes).where(candidate_assignment: assignment)
                     .includes(:document_type, files: { file_attachment: :blob }).order(:id)
      end

      def add_file(zip, path, file)
        zip.put_next_entry(path)
        file.file.blob.download { |chunk| zip.write(chunk) }
        @file_count += 1
      end

      def file_name(document, file, index)
        name = FolderName.clean(document.document_type.name_en).presence || 'Document'
        part = part_label(document, file, index)
        "#{part ? "#{name} - #{part}" : name}#{extension(file)}"
      end

      # Only a document of several files names its parts.
      def part_label(document, file, index)
        return if document.files.size < 2

        PART_LABELS.fetch(file.side_code) { "#{file.side_code == 'certificate' ? 'certificate' : 'part'} #{index + 1}" }
      end

      def extension(file)
        from_name = File.extname(file.original_filename.to_s).downcase
        return from_name if from_name.match?(/\A\.[a-z0-9]{1,5}\z/)

        Rack::Mime::MIME_TYPES.invert.fetch(file.content_type.to_s, '')
      end

      def unique_path(used, folder, name)
        base = File.basename(name, '.*')
        extension = File.extname(name)
        candidate = "#{folder}/#{name}"
        counter = 1
        while used.include?(candidate)
          counter += 1
          candidate = "#{folder}/#{base} (#{counter})#{extension}"
        end
        used << candidate
        candidate
      end
    end
  end
end
