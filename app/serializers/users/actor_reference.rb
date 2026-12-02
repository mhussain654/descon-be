# frozen_string_literal: true

module Users
  # How every staff "who did it" is shown in API responses: the staff member's
  # public id, role and name, so screens can say "Adil (Developer)" rather than
  # only the role. `name` is nil for an account nobody has named yet.
  module ActorReference
    def self.call(user)
      return nil if user.nil?

      { id: user.public_id, role: user.role, name: user.name }
    end
  end
end
