# frozen_string_literal: true

module Admin
  module Candidates
    # Updates a candidate's own profile fields and, only before any document
    # has actually been uploaded, its project/country/craft. CNIC (the
    # candidate's own login identifier) can be corrected only by staff with the
    # developer-only `edit_candidate_cnic` permission, never to another
    # candidate's CNIC, and never on or to the store review account.
    # The registration (file) number can be set, changed or cleared at any stage; it is unique across
    # the organisation and is the KuickPay registration number (adding it at Fee Pending issues the voucher).
    #
    # Document requirements are resolved *live* from the assignment's
    # project/country/craft on every read (Candidates::Documents::
    # RequirementResolver), never frozen at a point in time -- so changing
    # them is only actually risky once a document has been uploaded against
    # the old requirement set. `registered` auto-advances to
    # `documents_pending` immediately on creation
    # (CandidateWorkflows::AutomaticTransitionService), so locking this
    # purely to `registered` would make the fields practically uneditable in
    # real use; the true safe boundary is "no document uploaded yet," i.e.
    # one of PRE_DOCUMENT_STAGE_CODES. Those stages open every mobilization
    # process, so a country change there also moves the candidate onto the
    # new country's process without losing their place.
    #
    # `expected_updated_at`, when supplied, must match the current combined
    # candidate/assignment state (the more recent of the two `updated_at`
    # values) or the update is rejected as stale -- the same
    # someone-changed-this-first protection the workflow feature gives
    # transitions via `expected_current_stage_code`, adapted here since a
    # profile edit is a plain attribute update, not a stage transition.
    # rubocop:disable Metrics/ClassLength
    class UpdateService < ApplicationService
      PRE_DOCUMENT_STAGE_CODES = %w[registered documents_pending].freeze

      # Shared with Admin::CandidateSerializer, which exposes this same
      # boolean to the frontend as `assignment.fields_editable` -- the single
      # source of truth for the lock boundary, so the frontend never has to
      # duplicate this business rule to decide whether to render the
      # project/country/craft fields as read-only.
      def self.assignment_fields_editable?(assignment)
        assignment.present? && PRE_DOCUMENT_STAGE_CODES.include?(assignment.current_workflow_stage.code)
      end

      # Symbols, not strings -- `@provided_fields` comes from a
      # double-splatted keyword-argument hash, whose keys are always symbols.
      ASSIGNMENT_FIELD_CODES = %i[country_code project_code craft_code campaign_id].freeze
      AUDITED_CANDIDATE_FIELDS = %w[
        cnic full_name mobile_number email passport_number preferred_locale
        next_of_kin_name next_of_kin_relationship next_of_kin_mobile_number next_of_kin_cnic
      ].freeze
      FIELD_VALIDATIONS = {
        cnic: :validate_cnic!, full_name: :validate_full_name!, mobile_number: :validate_mobile_number!,
        email: :validate_email!, passport_number: :validate_passport_number!,
        preferred_locale: :validate_preferred_locale!
      }.freeze

      Params = Struct.new(
        :actor, :candidate, :cnic, :full_name, :mobile_number, :email, :passport_number, :preferred_locale,
        :next_of_kin_name, :next_of_kin_relationship, :next_of_kin_mobile_number, :next_of_kin_cnic,
        :country_code, :project_code, :craft_code, :campaign_id, :registration_number, :expected_updated_at,
        keyword_init: true
      )

      def initialize(**params)
        @params = Params.new(**params)
        # Not `.compact`'d -- a key's mere *presence* in the request payload
        # means the client intends to set it (including to blank, which
        # `validate_passport_number!` treats as "clear it"), distinct from a
        # key the client never sent at all (a real partial-update PATCH body
        # only includes fields actually being changed).
        @provided_fields = params.except(:actor, :candidate, :expected_updated_at).keys
      end

      def call
        validate_actor!
        validate_staleness!
        validate_payload!

        save_changes!
        @params.candidate.reload
      end

      private

      def save_changes!
        CandidateAssignment.transaction do
          @values_before = audited_values
          update_candidate!
          update_assignment! if assignment_fields_provided? || provided?(:registration_number)
          record_audit!
          issue_waiting_fee_voucher! if @registration_number_added
        end
      rescue ActiveRecord::RecordNotUnique => e
        # Another request saved the same registration number between our check and the save.
        raise DuplicateRegistrationNumberError if e.message.include?('_on_registration_number')

        raise
      end

      def assignment
        @assignment ||= @params.candidate.current_assignment
      end

      def combined_updated_at
        [@params.candidate.updated_at, assignment&.updated_at].compact.max
      end

      def validate_actor!
        raise InactiveAccountError unless @params.actor&.active_staff_account?
        raise ForbiddenError unless @params.actor.permission?('manage_candidates')
      end

      def validate_staleness!
        return if @params.expected_updated_at.blank?

        expected = Time.iso8601(@params.expected_updated_at.to_s)
        raise StaleCandidateError unless expected.to_i == combined_updated_at&.to_i
      rescue ArgumentError
        raise ValidationError.new(field: 'expected_updated_at', message: I18n.t('api.errors.validation_failed'))
      end

      def validate_payload!
        FIELD_VALIDATIONS.each { |field, validation| send(validation) if provided?(field) }
        validate_next_of_kin! if next_of_kin_fields_provided?
        validate_assignment_fields! if assignment_fields_provided?
        validate_registration_number! if provided?(:registration_number)
      end

      # A whole number (or blank to clear it) that no other candidate has.
      def validate_registration_number!
        parsed = ::Candidates::RegistrationNumberParser.call(@params.registration_number)
        raise_validation_error('registration_number', 'api.errors.candidate_registration_number_invalid') unless
          parsed.valid?
        raise DuplicateRegistrationNumberError if
          CandidateAssignment.registration_number_taken?(parsed.value, except: assignment)

        @registration_number = parsed.value
      end

      def assignment_fields_provided?
        @provided_fields.intersect?(ASSIGNMENT_FIELD_CODES)
      end

      def next_of_kin_fields_provided?
        @provided_fields.intersect?(next_of_kin_fields)
      end

      def next_of_kin_fields
        %i[next_of_kin_name next_of_kin_relationship next_of_kin_mobile_number next_of_kin_cnic]
      end

      def validate_next_of_kin!
        values = next_of_kin_fields.index_with { |field| next_of_kin_value(field) }
        return if values.values.all?(&:blank?)

        validate_next_of_kin_presence!(values)
        validate_next_of_kin_mobile_number!(values.fetch(:next_of_kin_mobile_number))
        return if values.fetch(:next_of_kin_cnic).match?(Candidate::CNIC_FORMAT)

        raise_validation_error('next_of_kin_cnic', 'api.errors.next_of_kin_cnic_invalid')
      end

      def validate_next_of_kin_presence!(values)
        values.each do |field, value|
          raise_validation_error(field.to_s, 'api.errors.next_of_kin_field_required') if value.blank?
        end
      end

      def validate_next_of_kin_mobile_number!(value)
        return if value.match?(Candidate::MOBILE_NUMBER_FORMAT)

        raise_validation_error('next_of_kin_mobile_number', 'api.errors.next_of_kin_mobile_number_invalid')
      end

      def next_of_kin_value(field)
        raw_value = provided?(field) ? @params.public_send(field) : @params.candidate.public_send(field)
        return normalized_mobile_number(raw_value).presence if field == :next_of_kin_mobile_number
        return ::Candidates::CnicNormalizer.call(raw_value).presence if field == :next_of_kin_cnic

        raw_value.to_s.strip.presence
      end

      def validate_cnic!
        raise ForbiddenError unless @params.actor.permission?('edit_candidate_cnic')

        value = ::Candidates::CnicNormalizer.call(@params.cnic)
        raise_validation_error('cnic', 'api.errors.cnic_invalid') unless value.match?(Candidate::CNIC_FORMAT)
        raise DuplicateCnicError if Candidate.where(cnic: value).where.not(id: @params.candidate.id).exists?

        raise_validation_error('cnic', 'api.errors.candidate_cnic_store_review') if store_review_cnic?(value)
      end

      # The store review account keeps its configured CNIC, and nobody else takes it.
      def store_review_cnic?(value)
        StoreReview::Account.candidate?(@params.candidate) || StoreReview::Account.cnic?(value)
      end

      def validate_full_name!
        return if @params.full_name.to_s.strip.present?

        raise_validation_error('full_name', 'api.errors.candidate_full_name_required')
      end

      def validate_mobile_number!
        value = normalized_mobile_number(@params.mobile_number)
        unless value.match?(Candidate::MOBILE_NUMBER_FORMAT)
          raise_validation_error('mobile_number', 'api.errors.candidate_mobile_number_invalid')
        end
        raise DuplicateMobileNumberError if other_candidate_has_mobile_number?(value)
      end

      def other_candidate_has_mobile_number?(value)
        Candidate.where(mobile_number: value).where.not(id: @params.candidate.id).exists?
      end

      # Blank clears it.
      def validate_email!
        email = ::Candidate.normalized_email(@params.email)
        raise InvalidEmailError.new(field: 'email') if email && !::Candidate.valid_email?(email)
      end

      def validate_passport_number!
        value = normalized_passport_number(@params.passport_number)
        return if value.blank?

        unless value.match?(Candidate::PASSPORT_NUMBER_FORMAT)
          raise_validation_error('passport_number', 'api.errors.candidate_passport_number_invalid')
        end
        raise DuplicatePassportNumberError if other_candidate_has_passport?(value)
      end

      def other_candidate_has_passport?(value)
        Candidate.where(passport_number: value).where.not(id: @params.candidate.id).exists?
      end

      def validate_preferred_locale!
        value = @params.preferred_locale.to_s.strip.downcase
        return if Candidate::PREFERRED_LOCALES.include?(value)

        raise_validation_error('preferred_locale', 'api.errors.candidate_preferred_locale_invalid')
      end

      def validate_assignment_fields!
        raise_locked_error(locked_field_name) unless assignment_fields_editable?

        @country = validated_reference(Country, @params.country_code, field: 'country_code') if provided?(:country_code)
        @project = validated_reference(Project, @params.project_code, field: 'project_code') if provided?(:project_code)
        @craft = validated_reference(Craft, @params.craft_code, field: 'craft_code') if provided?(:craft_code)
        @campaign = validated_campaign if provided?(:campaign_id)
        validate_campaign_country!
      end

      # Among the campaigns the actor covers (Access::DataScope).
      def validated_campaign
        Access::DataScope.new(@params.actor).campaigns(Campaign.active).find_by(public_id: @params.campaign_id.to_s) ||
          raise_validation_error('campaign_id', 'api.errors.unknown_campaign')
      end

      # The campaign's country and the assignment's must agree after the change
      # (the Test campaign and pre-campaign assignments take any country).
      def validate_campaign_country!
        campaign = @campaign || assignment.campaign
        country = @country || assignment.country
        return if campaign&.country.nil? || campaign.country == country

        raise_validation_error(provided?(:campaign_id) ? 'campaign_id' : 'country_code',
                               'api.errors.country_not_in_campaign')
      end

      def provided?(field) = @provided_fields.include?(field)

      def locked_field_name
        (@provided_fields & ASSIGNMENT_FIELD_CODES).first.to_s
      end

      def assignment_fields_editable?
        self.class.assignment_fields_editable?(assignment)
      end

      def raise_locked_error(field)
        raise CandidateAssignmentFieldLockedError.new(field:)
      end

      def validated_reference(model, code, field:)
        record = model.active.find_by(code: code.to_s.strip.downcase)
        return record if record.present?

        raise_validation_error(field, "api.errors.unknown_#{field}")
      end

      def raise_validation_error(field, translation_key)
        raise ValidationError.new(field:, message: I18n.t(translation_key))
      end

      def update_candidate!
        attributes = candidate_attributes
        return if attributes.empty?

        @params.candidate.update!(attributes)
      end

      def candidate_attributes
        profile_attributes.merge(next_of_kin_fields.index_with { |field| next_of_kin_value(field) })
                          .slice(*@provided_fields)
      end

      def profile_attributes
        {
          cnic: ::Candidates::CnicNormalizer.call(@params.cnic),
          full_name: @params.full_name.to_s.strip,
          mobile_number: normalized_mobile_number(@params.mobile_number),
          email: ::Candidate.normalized_email(@params.email),
          passport_number: normalized_passport_number(@params.passport_number),
          preferred_locale: @params.preferred_locale.to_s.strip.downcase
        }
      end

      def update_assignment!
        attributes = assignment_attributes
        return if attributes.empty?

        had_registration_number = assignment.registration_number.present?
        save_assignment!(attributes)
        @registration_number_added = !had_registration_number && assignment.registration_number.present?
      end

      def save_assignment!(attributes)
        assignment.assign_attributes(attributes)
        if assignment.country_id_changed?
          assignment.mobilization_process = MobilizationProcess.resolve_for(assignment.country)
        end
        assignment.save!
      end

      # A candidate who reached Fee Pending without a registration number got no voucher; once staff add the
      # number, the same job that runs on entering the stage issues it and has KuickPay text the Kuickpay ID
      # (and our fee SMS, deduplicated per stage entry). Enqueued in the transaction, so only if the edit commits.
      def issue_waiting_fee_voucher!
        stage = assignment.current_workflow_stage
        return unless stage.code == 'fee_pending'

        entry = assignment.candidate_stage_histories.where(to_workflow_stage: stage).order(:occurred_at, :id).last
        return if entry.blank?

        ::Payments::IssueFeeVoucherJob.perform_later(candidate_assignment_id: assignment.id, history_entry_id: entry.id)
      end

      def assignment_attributes
        attributes = { country_code: @country, project_code: @project, craft_code: @craft, campaign_id: @campaign }
                     .slice(*@provided_fields)
                     .transform_keys { |field| field.to_s.delete_suffix('_code').delete_suffix('_id').to_sym }
        provided?(:registration_number) ? attributes.merge(registration_number: @registration_number) : attributes
      end

      def normalized_mobile_number(raw_value)
        value = raw_value.to_s.strip
        digits = value.gsub(/\D/, '')
        value.start_with?('+') ? "+#{digits}" : digits
      end

      def normalized_passport_number(raw_value)
        raw_value.to_s.upcase.gsub(/\s+/, '').presence
      end

      def record_audit!
        ::Admin::Candidates::AuditRecorder.call(
          actor: @params.actor,
          candidate: @params.candidate,
          action_code: 'candidate_updated',
          changed_fields: @provided_fields.map(&:to_s),
          field_changes: ::AuditEvent::FieldChanges.between(@values_before, audited_values)
        )
      end

      # Every value this edit can change, for the audit log's old -> new values.
      def audited_values
        @params.candidate.slice(*AUDITED_CANDIDATE_FIELDS).symbolize_keys.merge(audited_assignment_values)
      end

      def audited_assignment_values
        return {} if assignment.blank?

        { country: assignment.country.code, project: assignment.project.code, craft: assignment.craft.code,
          campaign: assignment.campaign&.name, registration_number: assignment.registration_number }
      end
    end
    # rubocop:enable Metrics/ClassLength
  end
end
