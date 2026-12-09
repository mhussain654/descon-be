# frozen_string_literal: true

module Admin
  module DocumentDownloads
    # A candidate's folder in the ZIP: `Name_CNIC_FileNumber` (client's choice),
    # or `Name_CNIC` while no file number is set. Characters a file system
    # refuses become spaces.
    class FolderName
      UNSAFE = %r{[/\\:*?"<>|[:cntrl:]]}

      def self.call(candidate, assignment) = new(candidate, assignment).call

      def self.clean(text) = text.to_s.gsub(UNSAFE, ' ').squeeze(' ').strip

      def initialize(candidate, assignment)
        @candidate = candidate
        @assignment = assignment
      end

      def call
        parts = [@candidate.full_name, ::Candidates::CnicNormalizer.call(@candidate.cnic),
                 @assignment&.registration_number]
        parts.map { |part| self.class.clean(part) }.compact_blank.join('_').truncate(120, omission: '')
      end
    end
  end
end
