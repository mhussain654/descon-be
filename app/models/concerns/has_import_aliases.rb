# frozen_string_literal: true

# Other names a client's candidate file may use for a reference-data record
# (a country, project or craft), matched by the candidate import alongside
# its code and English name. Kept trimmed, lowercased and unique, and never
# claimed by another record of the same kind -- otherwise one file value
# could match two records.
module HasImportAliases
  extend ActiveSupport::Concern

  MAX_ALIASES = 20
  MAX_LENGTH = 100

  included do
    before_validation :normalize_import_aliases
    validate :import_aliases_well_formed
    validate :import_aliases_unclaimed

    scope :with_import_alias, ->(value) { where('? = ANY(import_aliases)', value) }
  end

  private

  def normalize_import_aliases
    self.import_aliases = Array(import_aliases).map { |value| value.to_s.squish.downcase }.compact_blank.uniq
  end

  def import_aliases_well_formed
    return if import_aliases.size <= MAX_ALIASES && import_aliases.all? { |value| value.length <= MAX_LENGTH }

    errors.add(:import_aliases, :import_aliases_invalid)
  end

  def import_aliases_unclaimed
    others = self.class.where.not(id:)
    taken = import_aliases.select do |value|
      others.exists?(code: value) || others.exists?(['LOWER(name_en) = ?', value]) ||
        others.with_import_alias(value).exists?
    end
    errors.add(:import_aliases, :import_alias_taken, value: taken.join(', ')) if taken.any?
  end
end
