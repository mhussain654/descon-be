# frozen_string_literal: true

# A documents ZIP can hold only some document types (only passports, only
# PCC...): the codes chosen, kept with the ZIP so the history can show them
# and a retry repeats them. Empty means every type.
class AddDocumentTypeCodesToCandidateDocumentDownloads < ActiveRecord::Migration[8.1]
  def change
    add_column :candidate_document_downloads, :document_type_codes, :string, array: true, default: [], null: false
  end
end
