# frozen_string_literal: true

module Api
  module V1
    module Admin
      # The app's "allow notifications" pop-up, shown or hidden and worded from
      # the Advanced settings page (developer-only). Audited.
      class PushPermissionPromptsController < ProtectedStaffController
        TEXT_FIELDS = %w[title_en title_ur body_en body_ur].freeze

        def show
          authorize_prompt

          render_success(data: ::PushPermissionPromptSetting.effective.prompt)
        end

        def update
          authorize_prompt

          render_success(data: update_setting!.prompt)
        end

        private

        def authorize_prompt
          authorize(::PushPermissionPromptSetting, :manage?, policy_class: ::Admin::ReferenceDataPolicy)
        end

        def update_setting!
          attributes = requested_attributes
          ::PushPermissionPromptSetting.transaction do
            record = ::PushPermissionPromptSetting.lock.find(::PushPermissionPromptSetting.current.id)
            record.update!(attributes.merge(updated_by: current_user))
            record_audit!(record)
            record
          end
        end

        # Only the fields sent are changed.
        def requested_attributes
          sent = params.expect(push_permission_prompt: [:show, *TEXT_FIELDS.map(&:to_sym)])
          attributes = sent.to_h.slice(*TEXT_FIELDS)
          attributes['show_prompt'] = boolean(sent[:show]) if sent.key?(:show)
          attributes
        end

        def boolean(value)
          return value if [true, false].include?(value)

          raise ValidationError.new(field: 'push_permission_prompt.show')
        end

        def record_audit!(record)
          changes = record.saved_changes.slice('show_prompt', *TEXT_FIELDS)
          return if changes.empty?

          ::AuditEvent.create!(
            actor: current_user, entity_type: 'PushPermissionPromptSetting', entity_id: record.id,
            action_code: 'push_permission_prompt_updated', request_id: request.request_id,
            occurred_at: Time.current, metadata: { changes: }
          )
        end
      end
    end
  end
end
