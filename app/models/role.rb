# frozen_string_literal: true

# A staff tier: its rank in the hierarchy, how far its data reaches, and the
# default module levels its users start from (Access::EffectiveAccess).
# System-defined roles are seeded and protected from being renamed or deleted;
# a developer may change their rank, scope and levels, or add tiers between.
class Role < ApplicationRecord
  include HasLocalizedName

  DEVELOPER = 'developer'
  SUPER_USER = 'super_user'
  BUSINESS_UNIT_ADMIN = 'business_unit_admin'
  EXECUTIVE = 'executive'

  # Ranks leave gaps so a tier can be added between two others.
  SYSTEM_ROLES = [
    # Every module, at the top. Assigned only from the Rails console.
    { code: DEVELOPER, rank: 100, scope_kind: 'all' },
    { code: SUPER_USER, rank: 80, scope_kind: 'all' },
    { code: BUSINESS_UNIT_ADMIN, rank: 60, scope_kind: 'countries' },
    { code: EXECUTIVE, rank: 40, scope_kind: 'campaigns' }
  ].freeze
  # How far a role's data reaches: every country, the user's assigned
  # countries, or the user's assigned campaigns (see Access::EffectiveAccess).
  SCOPE_KINDS = %w[all countries campaigns].freeze

  has_many :users, primary_key: :code, foreign_key: :role, inverse_of: :staff_role,
                   dependent: :restrict_with_exception
  has_many :role_permissions, dependent: :destroy
  has_many :permissions, through: :role_permissions
  has_many :module_levels, class_name: 'RoleModuleLevel', dependent: :destroy

  validates :code, presence: true, uniqueness: true, format: { with: /\A[a-z0-9_]+\z/ }
  validates :active, :system_defined, inclusion: { in: [true, false] }
  validates :scope_kind, inclusion: { in: SCOPE_KINDS }
  validates :rank, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  # Rank 0 is outside the hierarchy (the retired pre-tier roles), so only ranks above it are unique.
  validates :rank, uniqueness: { conditions: -> { where(active: true) } }, if: -> { active? && rank.to_i.positive? }
  validates :name_en, :name_ur, length: { maximum: 60 }
  validate :protect_system_definition_changes, on: :update

  before_destroy :prevent_system_destroy

  scope :active, -> { where(active: true) }

  # A name a developer gave the tier wins over the built-in translation; a tier
  # a developer added has only its own names.
  def name_for(locale: I18n.locale)
    localized_name_from_columns(locale).presence || localized_name_from_i18n(locale) ||
      (name_en.presence if locale.to_sym != :en) || code.humanize
  end

  # The I18n key prefix under which this model's translated names are looked up.
  def self.i18n_name_scope
    'reference_data.roles'
  end

  # Codes of the active roles at or below the given rank, highest first.
  def self.codes_up_to_rank(rank) = where(active: true, rank: ..rank).order(rank: :desc, code: :asc).pluck(:code)

  private

  # Callback: blocks deletion of any role that is marked as system-defined in the database.
  def prevent_system_destroy
    return unless system_defined_in_database

    errors.add(:base, :invalid)
    throw :abort
  end

  # Blocks changes to the code or system_defined flag on a role that is system-defined.
  def protect_system_definition_changes
    return unless system_defined_in_database

    restricted_fields = %w[code system_defined]
    return unless changes_to_save.keys.intersect?(restricted_fields)

    errors.add(:base, :invalid)
  end
end
