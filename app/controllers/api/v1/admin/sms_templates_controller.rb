# frozen_string_literal: true

module Api
  module V1
    module Admin
      # Lets a developer view and edit each send.pk message's template ids and
      # on/off switch (SmsTemplate), and add their own (custom) messages -- with
      # a name, the values their template uses and the stage they go out on --
      # which can be deleted while nothing was sent with them. Built-in
      # messages are fixed in code: edited, never added or removed. Every
      # change is audited.
      class SmsTemplatesController < ProtectedStaffController
        UPDATE_PARAMS = %i[template_id_en template_id_ur enabled].freeze
        CUSTOM_PARAMS = [:name_en, :name_ur, :workflow_stage_code, { custom_variables: [] }].freeze
        AUDITED_FIELDS = %w[template_id_en template_id_ur enabled name_en name_ur workflow_stage_code
                            custom_variables].freeze

        def index
          authorize ::SmsTemplate, policy_class: ::Admin::SmsTemplatePolicy

          render_success(data: ordered_templates.map { |template| serialized(template) })
        end

        # Adds a custom message.
        def create
          authorize ::SmsTemplate, policy_class: ::Admin::SmsTemplatePolicy

          record = ::SmsTemplate.transaction do
            ::SmsTemplate.create!(create_params.merge(custom: true, updated_by: current_user))
                         .tap { |created| record_audit!(created, action_code: 'sms_template_created') }
          end
          render_success(data: serialized(record), status: :created)
        end

        def update
          authorize ::SmsTemplate, policy_class: ::Admin::SmsTemplatePolicy

          render_success(data: serialized(update_template!))
        end

        # Deletes a custom message nothing was sent with yet; one that was is switched off instead.
        def destroy
          authorize ::SmsTemplate, policy_class: ::Admin::SmsTemplatePolicy

          record = template_scope.find_by!(message_code: params.expect(:message_code), custom: true)
          raise ::ReferenceDataInUseError if ::CandidateSmsDelivery.exists?(message_code: record.message_code)

          ::SmsTemplate.transaction do
            record.destroy!
            record_audit!(record, action_code: 'sms_template_deleted')
          end
          render_success(data: { message_code: record.message_code, deleted: true })
        end

        private

        # Listed in the order the messages reach a candidate.
        def ordered_templates
          ::SmsTemplate.ordered(template_scope.includes(:updated_by))
        end

        def template_scope
          policy_scope(::SmsTemplate, policy_scope_class: ::Admin::SmsTemplatePolicy::Scope)
        end

        def update_template!
          ::SmsTemplate.transaction do
            record = template_scope.lock.find_by!(message_code: params.expect(:message_code))
            record.update!(update_params(record).merge(updated_by: current_user))
            record_audit!(record)
            record
          end
        end

        # A custom message's name, values and stage are editable too.
        def update_params(record)
          params.expect(sms_template: record.custom? ? UPDATE_PARAMS + CUSTOM_PARAMS : UPDATE_PARAMS)
        end

        def create_params
          params.expect(sms_template: [:message_code, *UPDATE_PARAMS, *CUSTOM_PARAMS])
        end

        def record_audit!(record, action_code: 'sms_template_updated')
          changes = record.saved_changes.slice(*AUDITED_FIELDS)
          return if changes.empty? && action_code == 'sms_template_updated'

          ::AuditEvent.create!(
            actor: current_user, entity_type: 'SmsTemplate', entity_id: record.id,
            action_code:, request_id: request.request_id,
            occurred_at: Time.current, metadata: { message_code: record.message_code, changes: }
          )
        end

        def serialized(record)
          ::Admin::SmsTemplates::SmsTemplateSerializer.new(record).as_json
        end
      end
    end
  end
end
