# frozen_string_literal: true

# Other names a client's candidate file may use for a country, project or
# craft (e.g. "KSA" for Saudi Arabia, "961" for the Saudi Construction
# project), matched by the candidate import alongside the code and English
# name. Stored lowercased; edited in Advanced settings. A constant default
# does not rewrite these small tables.
class AddImportAliasesToReferenceData < ActiveRecord::Migration[8.1]
  TABLES = %i[countries projects crafts].freeze
  INITIAL_ALIASES = {
    countries: { 'saudi_arabia' => ['ksa'] },
    projects: { 'saudi_construction' => ['961'] },
    crafts: { 'scaffolder' => ['scafolder'], 'supervisor_mechanical' => ['supervisor mech'] }
  }.freeze

  def up
    TABLES.each { |table| add_column table, :import_aliases, :string, array: true, default: [], null: false }
    INITIAL_ALIASES.each do |table, aliases_by_code|
      aliases_by_code.each do |code, aliases|
        execute <<~SQL.squish
          UPDATE #{table} SET import_aliases = ARRAY[#{aliases.map { |value| connection.quote(value) }.join(', ')}]::varchar[]
          WHERE code = #{connection.quote(code)}
        SQL
      end
    end
  end

  def down
    TABLES.each { |table| remove_column table, :import_aliases }
  end
end
