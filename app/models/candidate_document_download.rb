# frozen_string_literal: true

# One ZIP of candidates' documents asked for on the Download documents page
# (Admin::DocumentDownloads::CreateService). Built in the background
# (BuildArchiveJob), kept for KEPT_FOR, then deleted (PurgeExpiredJob) or
# deleted sooner by staff (DeleteService); the row stays as the history of who
# downloaded what. A list of more than
# MAX_CANDIDATES becomes several ZIPs asked for together, each a part.
class CandidateDocumentDownload < ApplicationRecord
  # `all`: every submitted document not rejected; `verified`: only verified ones.
  DOCUMENT_SETS = %w[all verified].freeze
  # `document_type_codes` (DocumentType codes) narrows either set to those
  # types; empty means every type.
  # `with_documents`: only candidates with a file in the set; `everyone`: an
  # empty folder for each candidate without one.
  CANDIDATE_SETS = %w[with_documents everyone].freeze
  # `expired`: past its two days; `deleted`: removed by staff sooner. Either way
  # the file is gone and the row stays as history.
  STATUSES = %w[queued building ready failed expired deleted].freeze
  # Candidates in one ZIP, and ZIPs in one request.
  MAX_CANDIDATES = 200
  MAX_PARTS = 10
  KEPT_FOR = 2.days
  # The page's time estimate comes from what goes in the ZIP, not from the
  # number of candidates: each file is fetched from storage (about half a
  # second) and the bytes are written at about 2 MB a second. A typical
  # candidate, 10 files of 2 MB, comes to about 15 seconds; a candidate with
  # no documents adds nothing.
  ESTIMATED_SECONDS_PER_FILE = 0.5
  ESTIMATED_BYTES_PER_SECOND = 2.megabytes

  belongs_to :requested_by, class_name: 'User'
  belongs_to :campaign, optional: true

  has_one_attached :archive

  before_validation :assign_public_id, on: :create

  validates :public_id, presence: true, uniqueness: true
  validates :group_id, presence: true
  validates :document_set, inclusion: { in: DOCUMENT_SETS }
  validates :candidate_set, inclusion: { in: CANDIDATE_SETS }
  validates :part_count, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: MAX_PARTS }
  validates :part_number, numericality: { only_integer: true, greater_than: 0,
                                          less_than_or_equal_to: :part_count }
  validates :status, inclusion: { in: STATUSES }
  validates :candidate_count, numericality: { only_integer: true, greater_than: 0,
                                              less_than_or_equal_to: MAX_CANDIDATES }

  # Newest request first; a request's parts together, part 1 first.
  NEWEST_GROUP_FIRST = 'MAX(candidate_document_downloads.id) ' \
                       'OVER (PARTITION BY candidate_document_downloads.group_id) DESC'
  scope :newest_first, -> { order(Arel.sql(NEWEST_GROUP_FIRST), :part_number, :id) }

  # Ready but past its time counts as expired before the hourly purge removes the file.
  def current_status
    return 'expired' if status == 'ready' && expires_at&.past?

    status
  end

  def downloadable? = current_status == 'ready' && archive.attached?

  # `candidate-documents-2026-12-08.zip`; with the craft filtered on,
  # `candidate-documents-Fitter-Mech-2026-12-08.zip`; `...-part-1-of-2.zip` for a part.
  def archive_filename
    craft = Admin::DocumentDownloads::FolderName.clean(craft_name).tr(' ', '-')
    part = part_count > 1 ? "-part-#{part_number}-of-#{part_count}" : ''
    ['candidate-documents', craft.presence, "#{created_at.to_date.iso8601}#{part}.zip"].compact.join('-')
  end

  private

  # A ZIP asked for alone is its own group; CreateService gives a request's parts one.
  def assign_public_id
    self.public_id ||= SecureRandom.uuid
    self.group_id ||= SecureRandom.uuid
  end
end
