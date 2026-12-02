# frozen_string_literal: true

module Admin
  module SmsContacts
    # One contact group with how many contacts are in it.
    class GroupSerializer
      def initialize(group, member_count:)
        @group = group
        @member_count = member_count
      end

      def as_json(*)
        { id: @group.public_id, name: @group.name, member_count: @member_count,
          created_by: ::Users::ActorReference.call(@group.created_by), created_at: @group.created_at.utc.iso8601,
          updated_at: @group.updated_at.utc.iso8601 }
      end
    end
  end
end
