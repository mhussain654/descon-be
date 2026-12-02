# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Contact SMS groups (developers only), like WhatsApp groups: list them with
      # their member counts, create one, rename one, or delete one (its contacts
      # stay in the contact book). Uploads add members (SmsContactImportsController).
      class SmsContactGroupsController < ProtectedStaffController
        include AdminContactSmsHandling

        def index
          authorize_contact_sms
          groups = contact_sms_scope(::SmsContactGroup).includes(:created_by).order(updated_at: :desc).to_a
          counts = ::SmsContactGroupMembership.where(sms_contact_group_id: groups.map(&:id))
                                              .group(:sms_contact_group_id).count
          render_success(data: groups.map { |group| serialized(group, counts.fetch(group.id, 0)) })
        end

        def create
          authorize_contact_sms
          group = ::SmsContactGroup.create!(name: group_params[:name].to_s, created_by: current_user)
          audit!(group, 'sms_contact_group_created')
          render_success(data: serialized(group, 0), status: :created)
        end

        def update
          authorize_contact_sms
          rename!(group_params[:name].to_s)
          render_success(data: serialized(group, group.memberships.count))
        end

        def destroy
          authorize_contact_sms
          audit!(group, 'sms_contact_group_deleted', member_count: group.memberships.count)
          group.destroy!
          head :no_content
        end

        private

        def rename!(name)
          before = group.name
          group.update!(name:)
          audit!(group, 'sms_contact_group_renamed', changes: { 'name' => [before, group.name] })
        end

        def group = @group ||= contact_sms_scope(::SmsContactGroup).find_by!(public_id: params.expect(:id))

        def group_params = params.expect(sms_contact_group: [:name])

        def serialized(group, count) = ::Admin::SmsContacts::GroupSerializer.new(group, member_count: count).as_json

        def audit!(group, action_code, **metadata)
          AuditEvent.create!(actor: current_user, entity_type: 'SmsContactGroup', entity_id: group.id, action_code:,
                             request_id: request.request_id, occurred_at: Time.current,
                             metadata: { sms_contact_group_public_id: group.public_id, **metadata })
        end
      end
    end
  end
end
