# frozen_string_literal: true

# A test database prepared with db:prepare (as CI does) also holds the seeded
# document checklists, including requirements for every country. A spec that
# sets up its own requirements calls this first, so only those count towards
# "documents approved" -- whatever else the database holds. Runs inside the
# example's transaction, so it is rolled back afterwards.
module DocumentRequirementIsolation
  def only_spec_document_requirements!
    DocumentRequirement.update_all(active: false) # rubocop:disable Rails/SkipsModelValidations
  end
end

RSpec.configure do |config|
  config.include DocumentRequirementIsolation
end
