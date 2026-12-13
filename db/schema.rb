# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_13_100000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "access_control_settings", force: :cascade do |t|
    t.boolean "singleton_guard", default: true, null: false
    t.boolean "cascade_removal", default: true, null: false
    t.integer "min_active_super_users", default: 1, null: false
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["singleton_guard"], name: "index_access_control_settings_on_singleton_guard", unique: true
    t.index ["updated_by_id"], name: "index_access_control_settings_on_updated_by_id"
    t.check_constraint "min_active_super_users >= 1 AND min_active_super_users <= 20", name: "access_control_settings_min_super_users"
    t.check_constraint "singleton_guard", name: "access_control_settings_singleton"
  end

  create_table "access_modules", force: :cascade do |t|
    t.string "code", null: false
    t.integer "position", null: false
    t.string "allowed_levels", null: false, array: true
    t.boolean "active", default: true, null: false
    t.boolean "system_defined", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_access_modules_on_code", unique: true
    t.check_constraint "cardinality(allowed_levels) > 0 AND allowed_levels <@ ARRAY['read'::character varying, 'write'::character varying, 'delete'::character varying, 'manage'::character varying]", name: "access_modules_allowed_levels"
    t.check_constraint "code::text ~ '^[a-z0-9_]+$'::text", name: "access_modules_code_format"
  end

  create_table "active_storage_attachments", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.bigint "record_id", null: false
    t.string "record_type", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.string "content_type"
    t.datetime "created_at", null: false
    t.string "filename", null: false
    t.string "key", null: false
    t.text "metadata"
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "ai_call_operational_settings", force: :cascade do |t|
    t.integer "admin_trigger_rate_limit_per_hour"
    t.integer "calling_hours_end"
    t.integer "calling_hours_start"
    t.datetime "created_at", null: false
    t.integer "daily_outbound_call_limit"
    t.string "human_transfer_phone_number"
    t.integer "max_call_duration_minutes"
    t.integer "outbound_trigger_cooldown_minutes"
    t.boolean "singleton_guard", default: true, null: false
    t.datetime "updated_at", null: false
    t.bigint "updated_by_id"
    t.index ["singleton_guard"], name: "index_ai_call_operational_settings_on_singleton_guard", unique: true
    t.index ["updated_by_id"], name: "index_ai_call_operational_settings_on_updated_by_id"
    t.check_constraint "admin_trigger_rate_limit_per_hour >= 0", name: "ai_call_operational_settings_admin_trigger_rate_limit_per_hour_"
    t.check_constraint "calling_hours_end IS NULL OR calling_hours_end >= 0 AND calling_hours_end <= 23", name: "ai_call_operational_settings_calling_hours_end_range"
    t.check_constraint "calling_hours_start IS NULL OR calling_hours_start >= 0 AND calling_hours_start <= 23", name: "ai_call_operational_settings_calling_hours_start_range"
    t.check_constraint "daily_outbound_call_limit >= 0", name: "ai_call_operational_settings_daily_outbound_call_limit_non_nega"
    t.check_constraint "human_transfer_phone_number IS NULL OR human_transfer_phone_number::text ~ '^\\+?\\d{10,15}$'::text", name: "ai_call_operational_settings_human_transfer_phone_number_format"
    t.check_constraint "max_call_duration_minutes >= 0", name: "ai_call_operational_settings_max_call_duration_minutes_non_nega"
    t.check_constraint "outbound_trigger_cooldown_minutes >= 0", name: "ai_call_operational_settings_outbound_trigger_cooldown_minutes_"
  end

  create_table "app_announcements", force: :cascade do |t|
    t.string "public_id", null: false
    t.bigint "created_by_id", null: false
    t.bigint "candidate_id"
    t.string "title_en"
    t.string "title_ur"
    t.text "body_en"
    t.text "body_ur"
    t.jsonb "filters", default: {}, null: false
    t.integer "recipient_count", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "campaign_id"
    t.index ["campaign_id"], name: "index_app_announcements_on_campaign_id"
    t.index ["candidate_id"], name: "index_app_announcements_on_candidate_id"
    t.index ["created_at"], name: "index_app_announcements_on_created_at"
    t.index ["created_by_id"], name: "index_app_announcements_on_created_by_id"
    t.index ["public_id"], name: "index_app_announcements_on_public_id", unique: true
    t.check_constraint "body_en IS NOT NULL OR body_ur IS NOT NULL", name: "app_announcements_have_a_message"
  end

  create_table "app_feature_settings", force: :cascade do |t|
    t.boolean "singleton_guard", default: true, null: false
    t.boolean "card_payment_enabled", default: true, null: false
    t.boolean "voucher_payment_enabled", default: true, null: false
    t.boolean "progress_sms_enabled", default: true, null: false
    t.boolean "automatic_calls_enabled", default: true, null: false
    t.boolean "bulk_calls_enabled", default: true, null: false
    t.boolean "document_ocr_enabled", default: true, null: false
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "document_identity_check_enabled", default: false, null: false
    t.integer "voucher_due_days", default: 15, null: false
    t.integer "voucher_grace_days", default: 2, null: false
    t.boolean "in_app_notifications_enabled", default: false, null: false
    t.boolean "notification_bell_enabled", default: true, null: false
    t.boolean "notification_tab_enabled", default: false, null: false
    t.boolean "access_scoping_enabled", default: false, null: false
    t.boolean "document_approval_enabled", default: false, null: false
    t.index ["singleton_guard"], name: "index_app_feature_settings_on_singleton_guard", unique: true
    t.index ["updated_by_id"], name: "index_app_feature_settings_on_updated_by_id"
    t.check_constraint "voucher_due_days >= 1 AND voucher_due_days <= 60", name: "app_feature_settings_voucher_due_days_range"
    t.check_constraint "voucher_grace_days >= 0 AND voucher_grace_days <= 15", name: "app_feature_settings_voucher_grace_days_range"
  end

  create_table "audit_events", force: :cascade do |t|
    t.string "action_code", null: false
    t.bigint "actor_id"
    t.bigint "candidate_assignment_id"
    t.bigint "candidate_id"
    t.datetime "created_at", null: false
    t.bigint "entity_id", null: false
    t.string "entity_type", null: false
    t.jsonb "metadata", default: {}, null: false
    t.text "note"
    t.datetime "occurred_at", null: false
    t.string "reason_code"
    t.string "request_id"
    t.datetime "updated_at", null: false
    t.index ["actor_id", "occurred_at"], name: "index_audit_events_on_actor_and_occurred_at"
    t.index ["actor_id"], name: "index_audit_events_on_actor_id"
    t.index ["candidate_assignment_id", "occurred_at"], name: "index_audit_events_on_assignment_and_occurred_at"
    t.index ["candidate_assignment_id"], name: "index_audit_events_on_candidate_assignment_id"
    t.index ["candidate_id", "occurred_at"], name: "index_audit_events_on_candidate_and_occurred_at"
    t.index ["candidate_id"], name: "index_audit_events_on_candidate_id"
    t.index ["entity_type", "entity_id", "occurred_at"], name: "index_audit_events_on_entity_and_occurred_at"
    t.index ["request_id"], name: "index_audit_events_on_request_id"
    t.check_constraint "action_code::text ~ '^[a-z0-9_]+$'::text", name: "audit_events_action_code_format"
    t.check_constraint "entity_type::text <> 'ReferenceData'::text OR metadata ? 'reference_type'::text", name: "reference_data_audits_include_type"
    t.check_constraint "reason_code IS NULL OR reason_code::text ~ '^[a-z0-9_]+$'::text", name: "audit_events_reason_code_format"
  end

  create_table "authentication_events", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "event_code", null: false
    t.string "identifier_masked"
    t.string "ip_address"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "occurred_at", null: false
    t.string "request_id", null: false
    t.bigint "session_id"
    t.datetime "updated_at", null: false
    t.string "user_agent"
    t.bigint "user_id"
    t.index ["event_code"], name: "index_authentication_events_on_event_code"
    t.index ["occurred_at"], name: "index_authentication_events_on_occurred_at"
    t.index ["session_id"], name: "index_authentication_events_on_session_id"
    t.index ["user_id"], name: "index_authentication_events_on_user_id"
  end

  create_table "bulk_call_batch_items", force: :cascade do |t|
    t.bigint "bulk_call_batch_id", null: false
    t.bigint "candidate_id", null: false
    t.bigint "candidate_assignment_id", null: false
    t.bigint "candidate_ai_call_id"
    t.string "status", default: "queued", null: false
    t.string "skip_reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["bulk_call_batch_id", "candidate_id"], name: "index_bulk_call_items_on_batch_and_candidate", unique: true
    t.index ["bulk_call_batch_id"], name: "index_bulk_call_batch_items_on_bulk_call_batch_id"
    t.index ["candidate_ai_call_id"], name: "index_bulk_call_batch_items_on_candidate_ai_call_id"
    t.index ["candidate_assignment_id", "status"], name: "index_bulk_call_items_on_assignment_and_status"
    t.index ["candidate_assignment_id"], name: "index_bulk_call_batch_items_on_candidate_assignment_id"
    t.index ["candidate_id"], name: "index_bulk_call_batch_items_on_candidate_id"
    t.check_constraint "status::text = ANY (ARRAY['queued'::character varying::text, 'placed'::character varying::text, 'skipped'::character varying::text, 'failed'::character varying::text])", name: "bulk_call_batch_items_status"
  end

  create_table "bulk_call_batches", force: :cascade do |t|
    t.string "public_id", null: false
    t.bigint "created_by_id", null: false
    t.bigint "robocall_voice_id", null: false
    t.string "provider_voice_id", null: false
    t.string "voice_name", null: false
    t.string "workflow_stage_code"
    t.jsonb "filters", default: {}, null: false
    t.integer "requested_limit", null: false
    t.integer "selected_count", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_bulk_call_batches_on_created_at"
    t.index ["created_by_id"], name: "index_bulk_call_batches_on_created_by_id"
    t.index ["public_id"], name: "index_bulk_call_batches_on_public_id", unique: true
    t.index ["robocall_voice_id"], name: "index_bulk_call_batches_on_robocall_voice_id"
    t.check_constraint "requested_limit > 0 AND selected_count > 0", name: "bulk_call_batches_counts_positive"
  end

  create_table "bulk_sms_batches", force: :cascade do |t|
    t.string "public_id", null: false
    t.bigint "created_by_id", null: false
    t.string "message_code", null: false
    t.string "message_name"
    t.string "workflow_stage_code"
    t.jsonb "filters", default: {}, null: false
    t.integer "requested_limit", null: false
    t.integer "selected_count", null: false
    t.integer "send_interval_seconds", null: false
    t.datetime "sends_until", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "audience", default: "candidates", null: false
    t.index ["created_at"], name: "index_bulk_sms_batches_on_created_at"
    t.index ["created_by_id"], name: "index_bulk_sms_batches_on_created_by_id"
    t.index ["public_id"], name: "index_bulk_sms_batches_on_public_id", unique: true
    t.check_constraint "audience::text = ANY (ARRAY['candidates'::character varying::text, 'contacts'::character varying::text])", name: "bulk_sms_batches_audience_values"
    t.check_constraint "requested_limit > 0 AND selected_count > 0 AND send_interval_seconds > 0", name: "bulk_sms_batches_counts_positive"
  end

  create_table "bulk_stage_update_items", force: :cascade do |t|
    t.bigint "bulk_stage_update_id", null: false
    t.bigint "candidate_id", null: false
    t.bigint "candidate_assignment_id", null: false
    t.integer "position", null: false
    t.string "status", default: "queued", null: false
    t.string "skip_reason"
    t.datetime "processed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["bulk_stage_update_id", "candidate_id"], name: "index_bulk_stage_update_items_on_batch_candidate", unique: true
    t.index ["bulk_stage_update_id", "position"], name: "index_bulk_stage_update_items_on_batch_position"
    t.index ["candidate_assignment_id"], name: "index_bulk_stage_update_items_on_candidate_assignment_id"
    t.index ["candidate_id"], name: "index_bulk_stage_update_items_on_candidate_id"
    t.check_constraint "(status::text = 'skipped'::text) = (skip_reason IS NOT NULL)", name: "bulk_stage_update_items_skip_reason"
    t.check_constraint "status::text = ANY (ARRAY['queued'::character varying::text, 'moved'::character varying::text, 'skipped'::character varying::text])", name: "bulk_stage_update_items_status"
  end

  create_table "bulk_stage_updates", force: :cascade do |t|
    t.string "public_id", null: false
    t.bigint "created_by_id", null: false
    t.bigint "campaign_id"
    t.string "from_stage_code", null: false
    t.string "to_stage_code", null: false
    t.jsonb "evidence", default: {}, null: false
    t.text "note"
    t.string "status", default: "queued", null: false
    t.integer "candidate_count", null: false
    t.integer "moved_count", default: 0, null: false
    t.integer "skipped_count", default: 0, null: false
    t.string "request_id", null: false
    t.datetime "started_at"
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["campaign_id"], name: "index_bulk_stage_updates_on_campaign_id"
    t.index ["created_at"], name: "index_bulk_stage_updates_on_created_at"
    t.index ["created_by_id"], name: "index_bulk_stage_updates_on_created_by_id"
    t.index ["public_id"], name: "index_bulk_stage_updates_on_public_id", unique: true
    t.check_constraint "candidate_count >= 1 AND candidate_count <= 100", name: "bulk_stage_updates_candidate_count"
    t.check_constraint "moved_count >= 0 AND skipped_count >= 0 AND (moved_count + skipped_count) <= candidate_count", name: "bulk_stage_updates_counts"
    t.check_constraint "status::text = ANY (ARRAY['queued'::character varying::text, 'running'::character varying::text, 'completed'::character varying::text])", name: "bulk_stage_updates_status"
  end

  create_table "campaigns", force: :cascade do |t|
    t.string "public_id", null: false
    t.string "code", null: false
    t.string "name", null: false
    t.string "kind", default: "regular", null: false
    t.bigint "country_id"
    t.boolean "active", default: true, null: false
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_campaigns_on_code", unique: true
    t.index ["country_id"], name: "index_campaigns_on_country_id"
    t.index ["created_by_id"], name: "index_campaigns_on_created_by_id"
    t.index ["kind"], name: "index_campaigns_one_test_campaign", unique: true, where: "((kind)::text = 'test'::text)"
    t.index ["public_id"], name: "index_campaigns_on_public_id", unique: true
    t.check_constraint "kind::text = 'test'::text OR country_id IS NOT NULL", name: "campaigns_regular_has_country"
    t.check_constraint "kind::text = ANY (ARRAY['regular'::character varying::text, 'test'::character varying::text])", name: "campaigns_kind"
  end

  create_table "candidate_ai_call_events", force: :cascade do |t|
    t.bigint "actor_id"
    t.bigint "candidate_ai_call_id", null: false
    t.datetime "created_at", null: false
    t.string "event_key", null: false
    t.string "event_source", null: false
    t.string "event_type", null: false
    t.datetime "occurred_at", null: false
    t.jsonb "payload", default: {}, null: false
    t.string "provider_code", null: false
    t.string "request_id"
    t.datetime "updated_at", null: false
    t.index ["actor_id"], name: "index_candidate_ai_call_events_on_actor_id"
    t.index ["candidate_ai_call_id", "occurred_at"], name: "index_candidate_ai_call_events_on_call_and_occurred_at"
    t.index ["candidate_ai_call_id"], name: "index_candidate_ai_call_events_on_candidate_ai_call_id"
    t.index ["provider_code", "event_key"], name: "index_candidate_ai_call_events_on_provider_code_and_event_key", unique: true
    t.check_constraint "event_source::text ~ '^[a-z0-9_]+$'::text", name: "candidate_ai_call_events_event_source_format"
    t.check_constraint "event_type::text ~ '^[a-z0-9_]+$'::text", name: "candidate_ai_call_events_event_type_format"
    t.check_constraint "provider_code::text ~ '^[a-z0-9_]+$'::text", name: "candidate_ai_call_events_provider_code_format"
  end

  create_table "candidate_ai_call_transcripts", force: :cascade do |t|
    t.bigint "candidate_ai_call_id", null: false
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.datetime "purged_at"
    t.datetime "recorded_at"
    t.string "recording_reference"
    t.datetime "redacted_at"
    t.text "transcript"
    t.datetime "updated_at", null: false
    t.index ["candidate_ai_call_id"], name: "index_candidate_ai_call_transcripts_on_candidate_ai_call_id", unique: true
  end

  create_table "candidate_ai_calls", force: :cascade do |t|
    t.string "agent_config_digest"
    t.datetime "answered_at"
    t.string "call_reason", null: false
    t.datetime "callback_requested_at"
    t.string "caller_number"
    t.string "caller_number_masked"
    t.bigint "candidate_assignment_id"
    t.bigint "candidate_id"
    t.bigint "communication_id", null: false
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.string "direction", null: false
    t.string "elevenlabs_agent_id"
    t.string "elevenlabs_agent_phone_number_id"
    t.string "elevenlabs_agent_version"
    t.string "elevenlabs_conversation_id"
    t.jsonb "extracted_data", default: {}, null: false
    t.string "extraction_schema_version"
    t.string "failure_code"
    t.text "failure_message"
    t.string "language_code", default: "en", null: false
    t.string "outcome"
    t.string "outcome_reason"
    t.string "prompt_template_code"
    t.string "prompt_template_version"
    t.string "provider_code", default: "elevenlabs", null: false
    t.string "provider_status"
    t.string "public_id", null: false
    t.text "review_notes"
    t.string "review_resolution"
    t.datetime "reviewed_at"
    t.bigint "reviewed_by_id"
    t.datetime "started_at"
    t.string "status", default: "requested", null: false
    t.text "summary"
    t.bigint "triggered_by_id"
    t.string "twilio_call_sid"
    t.datetime "updated_at", null: false
    t.integer "verification_attempts", default: 0, null: false
    t.string "verification_status", default: "not_applicable", null: false
    t.string "workflow_stage_code"
    t.string "robocall_call_id"
    t.string "provider_voice_id"
    t.index ["candidate_assignment_id", "workflow_stage_code"], name: "index_candidate_ai_calls_on_assignment_and_workflow_stage"
    t.index ["candidate_assignment_id"], name: "index_candidate_ai_calls_on_candidate_assignment_id"
    t.index ["candidate_id", "created_at"], name: "index_candidate_ai_calls_on_candidate_and_created_at"
    t.index ["candidate_id"], name: "index_candidate_ai_calls_on_candidate_id"
    t.index ["communication_id"], name: "index_candidate_ai_calls_on_communication_id", unique: true
    t.index ["elevenlabs_conversation_id"], name: "index_candidate_ai_calls_on_elevenlabs_conversation_id", unique: true, where: "(elevenlabs_conversation_id IS NOT NULL)"
    t.index ["public_id"], name: "index_candidate_ai_calls_on_public_id", unique: true
    t.index ["reviewed_by_id"], name: "index_candidate_ai_calls_on_reviewed_by_id"
    t.index ["robocall_call_id"], name: "index_candidate_ai_calls_on_robocall_call_id", unique: true, where: "(robocall_call_id IS NOT NULL)"
    t.index ["status", "updated_at"], name: "index_candidate_ai_calls_on_status_and_updated_at"
    t.index ["triggered_by_id"], name: "index_candidate_ai_calls_on_triggered_by_id"
    t.index ["twilio_call_sid"], name: "index_candidate_ai_calls_on_twilio_call_sid", unique: true, where: "(twilio_call_sid IS NOT NULL)"
    t.check_constraint "call_reason::text ~ '^[a-z0-9_]+$'::text", name: "candidate_ai_calls_call_reason_format"
    t.check_constraint "direction::text = ANY (ARRAY['inbound'::character varying::text, 'outbound'::character varying::text])", name: "candidate_ai_calls_direction"
    t.check_constraint "failure_code IS NULL OR failure_code::text ~ '^[a-z0-9_]+$'::text", name: "candidate_ai_calls_failure_code_format"
    t.check_constraint "language_code::text = ANY (ARRAY['en'::character varying::text, 'ur'::character varying::text])", name: "candidate_ai_calls_language_code"
    t.check_constraint "outcome IS NULL OR (outcome::text = ANY (ARRAY['answered'::character varying::text, 'not_answered'::character varying::text, 'callback_required'::character varying::text]))", name: "candidate_ai_calls_outcome"
    t.check_constraint "outcome_reason IS NULL OR outcome_reason::text ~ '^[a-z0-9_]+$'::text", name: "candidate_ai_calls_outcome_reason_format"
    t.check_constraint "provider_code::text ~ '^[a-z0-9_]+$'::text", name: "candidate_ai_calls_provider_code_format"
    t.check_constraint "status::text = ANY (ARRAY['requested'::character varying::text, 'queued'::character varying::text, 'ringing'::character varying::text, 'in_progress'::character varying::text, 'processing'::character varying::text, 'completed'::character varying::text, 'failed'::character varying::text, 'cancelled'::character varying::text])", name: "candidate_ai_calls_status"
    t.check_constraint "verification_attempts >= 0", name: "candidate_ai_calls_verification_attempts_non_negative"
    t.check_constraint "verification_status::text = ANY (ARRAY['not_applicable'::character varying::text, 'pending'::character varying::text, 'verified'::character varying::text, 'failed'::character varying::text, 'skipped'::character varying::text])", name: "candidate_ai_calls_verification_status"
    t.check_constraint "workflow_stage_code IS NULL OR workflow_stage_code::text ~ '^[a-z0-9_]+$'::text", name: "candidate_ai_calls_workflow_stage_code_format"
  end

  create_table "candidate_assignments", force: :cascade do |t|
    t.bigint "candidate_id", null: false
    t.bigint "country_id", null: false
    t.bigint "craft_id", null: false
    t.datetime "created_at", null: false
    t.bigint "created_by_id", null: false
    t.bigint "current_mobilization_process_stage_id", null: false
    t.bigint "current_workflow_stage_id", null: false
    t.bigint "mobilization_process_id", null: false
    t.bigint "project_id", null: false
    t.string "public_id", null: false
    t.string "qvc_outcome_code"
    t.date "qvc_outcome_date"
    t.datetime "updated_at", null: false
    t.decimal "onboarding_fee_amount", precision: 10, scale: 2
    t.integer "fee_version", default: 0, null: false
    t.bigint "campaign_id"
    t.bigint "registration_number"
    t.index ["campaign_id"], name: "index_candidate_assignments_on_campaign_id"
    t.index ["candidate_id", "created_at"], name: "index_candidate_assignments_on_candidate_id_and_created_at"
    t.index ["candidate_id"], name: "index_candidate_assignments_on_candidate_id"
    t.index ["country_id"], name: "index_candidate_assignments_on_country_id"
    t.index ["craft_id"], name: "index_candidate_assignments_on_craft_id"
    t.index ["created_by_id"], name: "index_candidate_assignments_on_created_by_id"
    t.index ["current_mobilization_process_stage_id"], name: "idx_on_current_mobilization_process_stage_id_0af2cae2ae"
    t.index ["current_workflow_stage_id", "created_at"], name: "index_candidate_assignments_on_stage_and_created_at"
    t.index ["current_workflow_stage_id"], name: "index_candidate_assignments_on_current_workflow_stage_id"
    t.index ["mobilization_process_id"], name: "index_candidate_assignments_on_mobilization_process_id"
    t.index ["project_id", "craft_id", "country_id"], name: "index_candidate_assignments_on_project_craft_country"
    t.index ["project_id"], name: "index_candidate_assignments_on_project_id"
    t.index ["public_id"], name: "index_candidate_assignments_on_public_id", unique: true
    t.index ["registration_number"], name: "index_candidate_assignments_on_registration_number", unique: true, where: "(registration_number IS NOT NULL)"
    t.check_constraint "onboarding_fee_amount IS NULL OR onboarding_fee_amount > 0::numeric", name: "candidate_onboarding_fee_positive"
    t.check_constraint "qvc_outcome_code IS NULL AND qvc_outcome_date IS NULL OR qvc_outcome_code IS NOT NULL AND qvc_outcome_date IS NOT NULL", name: "candidate_assignments_qvc_pair"
    t.check_constraint "qvc_outcome_code IS NULL OR qvc_outcome_code::text ~ '^[a-z0-9_]+$'::text", name: "candidate_assignments_qvc_outcome_code_format"
    t.check_constraint "registration_number > 0", name: "candidate_assignments_registration_number_positive"
  end

  create_table "candidate_bank_details", force: :cascade do |t|
    t.text "account_number", null: false
    t.text "account_title", null: false
    t.string "bank_name", null: false
    t.bigint "candidate_assignment_id", null: false
    t.datetime "created_at", null: false
    t.bigint "proof_byte_size", null: false
    t.string "proof_checksum_sha256"
    t.string "proof_content_type", null: false
    t.string "proof_filename", null: false
    t.string "public_id", null: false
    t.datetime "reviewed_at"
    t.bigint "reviewed_by_id"
    t.string "status_code", default: "submitted", null: false
    t.datetime "submitted_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.datetime "superseded_at"
    t.datetime "updated_at", null: false
    t.text "rejection_reason"
    t.datetime "checked_at"
    t.bigint "checked_by_id"
    t.index ["candidate_assignment_id", "status_code"], name: "index_candidate_bank_details_on_assignment_status"
    t.index ["candidate_assignment_id"], name: "index_candidate_bank_details_on_candidate_assignment_id"
    t.index ["candidate_assignment_id"], name: "index_candidate_bank_details_on_current_assignment", unique: true, where: "(superseded_at IS NULL)"
    t.index ["checked_by_id"], name: "index_candidate_bank_details_on_checked_by_id"
    t.index ["public_id"], name: "index_candidate_bank_details_on_public_id", unique: true
    t.index ["reviewed_by_id"], name: "index_candidate_bank_details_on_reviewed_by_id"
    t.check_constraint "(checked_at IS NULL) = (checked_by_id IS NULL)", name: "candidate_bank_details_checked_consistency"
    t.check_constraint "proof_byte_size > 0", name: "candidate_bank_details_proof_byte_size_positive"
    t.check_constraint "status_code::text = ANY (ARRAY['submitted'::character varying::text, 'verified'::character varying::text, 'rejected'::character varying::text])", name: "candidate_bank_details_status_code"
  end

  create_table "candidate_consents", force: :cascade do |t|
    t.datetime "accepted_at", null: false
    t.bigint "candidate_id", null: false
    t.datetime "created_at", null: false
    t.string "ip_address"
    t.string "policy_version", null: false
    t.string "public_id", null: false
    t.datetime "updated_at", null: false
    t.index ["candidate_id", "policy_version"], name: "index_candidate_consents_on_candidate_id_and_policy_version", unique: true
    t.index ["candidate_id"], name: "index_candidate_consents_on_candidate_id"
    t.index ["public_id"], name: "index_candidate_consents_on_public_id", unique: true
    t.check_constraint "public_id::text ~ '^[0-9a-f-]{36}$'::text", name: "candidate_consents_public_id_format"
  end

  create_table "candidate_document_downloads", force: :cascade do |t|
    t.string "public_id", null: false
    t.string "group_id", null: false
    t.bigint "requested_by_id", null: false
    t.bigint "campaign_id"
    t.string "document_set", null: false
    t.string "candidate_set", default: "with_documents", null: false
    t.string "craft_name"
    t.integer "part_number", default: 1, null: false
    t.integer "part_count", default: 1, null: false
    t.string "status", default: "queued", null: false
    t.bigint "candidate_ids", default: [], null: false, array: true
    t.integer "candidate_count", null: false
    t.integer "processed_count", default: 0, null: false
    t.integer "file_count", default: 0, null: false
    t.bigint "estimated_byte_size", default: 0, null: false
    t.bigint "byte_size"
    t.string "filter_codes", default: [], null: false, array: true
    t.datetime "started_at"
    t.datetime "completed_at"
    t.datetime "expires_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "document_type_codes", default: [], null: false, array: true
    t.index ["campaign_id"], name: "index_candidate_document_downloads_on_campaign_id"
    t.index ["created_at"], name: "index_candidate_document_downloads_on_created_at"
    t.index ["group_id"], name: "index_candidate_document_downloads_on_group_id"
    t.index ["public_id"], name: "index_candidate_document_downloads_on_public_id", unique: true
    t.index ["requested_by_id"], name: "index_candidate_document_downloads_on_requested_by_id"
    t.index ["status", "expires_at"], name: "index_candidate_document_downloads_on_status_and_expires_at"
    t.check_constraint "candidate_count > 0", name: "candidate_document_downloads_candidate_count_positive"
    t.check_constraint "candidate_set::text = ANY (ARRAY['with_documents'::character varying::text, 'everyone'::character varying::text])", name: "candidate_document_downloads_candidate_set"
    t.check_constraint "document_set::text = ANY (ARRAY['all'::character varying::text, 'verified'::character varying::text])", name: "candidate_document_downloads_document_set"
    t.check_constraint "part_number >= 1 AND part_number <= part_count", name: "candidate_document_downloads_part"
    t.check_constraint "status::text = ANY (ARRAY['queued'::character varying::text, 'building'::character varying::text, 'ready'::character varying::text, 'failed'::character varying::text, 'expired'::character varying::text, 'deleted'::character varying::text])", name: "candidate_document_downloads_status"
  end

  create_table "candidate_document_files", force: :cascade do |t|
    t.bigint "byte_size", null: false
    t.bigint "candidate_document_id", null: false
    t.string "checksum_sha256", null: false
    t.string "content_type", null: false
    t.datetime "created_at", null: false
    t.string "original_filename", null: false
    t.integer "position", null: false
    t.string "public_id", null: false
    t.string "side_code"
    t.datetime "updated_at", null: false
    t.index ["candidate_document_id", "position"], name: "idx_on_candidate_document_id_position_276861146b", unique: true
    t.index ["candidate_document_id"], name: "index_candidate_document_files_on_candidate_document_id"
    t.index ["checksum_sha256"], name: "index_candidate_document_files_on_checksum_sha256"
    t.index ["public_id"], name: "index_candidate_document_files_on_public_id", unique: true
    t.check_constraint "\"position\" > 0", name: "candidate_document_files_position_positive"
    t.check_constraint "byte_size > 0", name: "candidate_document_files_byte_size_positive"
    t.check_constraint "side_code IS NULL OR side_code::text ~ '^[a-z0-9_]+$'::text", name: "candidate_document_files_side_code_format"
  end

  create_table "candidate_document_submission_items", force: :cascade do |t|
    t.bigint "candidate_document_id", null: false
    t.bigint "candidate_document_submission_id", null: false
    t.datetime "created_at", null: false
    t.boolean "required", default: false, null: false
    t.string "requirement_code", null: false
    t.datetime "updated_at", null: false
    t.index ["candidate_document_id"], name: "index_candidate_doc_submission_items_on_document_id", unique: true
    t.index ["candidate_document_submission_id", "requirement_code"], name: "index_candidate_doc_submission_items_on_submission_and_code", unique: true
    t.index ["candidate_document_submission_id"], name: "index_candidate_doc_submission_items_on_submission_id"
    t.check_constraint "requirement_code::text ~ '^[a-z0-9_]+$'::text", name: "candidate_document_submission_items_requirement_code_format"
  end

  create_table "candidate_document_submissions", force: :cascade do |t|
    t.bigint "candidate_assignment_id", null: false
    t.datetime "created_at", null: false
    t.string "public_id", null: false
    t.string "request_id"
    t.string "status_code", null: false
    t.datetime "submitted_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.datetime "updated_at", null: false
    t.index ["candidate_assignment_id", "submitted_at"], name: "index_candidate_doc_submissions_on_assignment_and_submitted_at"
    t.index ["candidate_assignment_id"], name: "idx_on_candidate_assignment_id_2ba8883ed5"
    t.index ["public_id"], name: "index_candidate_document_submissions_on_public_id", unique: true
    t.check_constraint "status_code::text = 'submitted'::text", name: "candidate_document_submissions_status_code"
  end

  create_table "candidate_documents", force: :cascade do |t|
    t.bigint "candidate_assignment_id", null: false
    t.datetime "created_at", null: false
    t.string "document_number"
    t.bigint "document_type_id", null: false
    t.date "expires_on"
    t.date "issued_on"
    t.string "public_id", null: false
    t.text "rejection_reason"
    t.string "status_code", null: false
    t.datetime "superseded_at"
    t.datetime "updated_at", null: false
    t.datetime "uploaded_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.bigint "uploaded_by_id"
    t.datetime "verified_at"
    t.bigint "verified_by_id"
    t.string "next_of_kin_relation"
    t.boolean "rejected_automatically", default: false, null: false
    t.datetime "checked_at"
    t.bigint "checked_by_id"
    t.index ["candidate_assignment_id", "document_type_id", "status_code"], name: "index_candidate_documents_on_assignment_type_status"
    t.index ["candidate_assignment_id", "document_type_id"], name: "index_candidate_documents_on_current_requirement", unique: true, where: "(superseded_at IS NULL)"
    t.index ["candidate_assignment_id"], name: "index_candidate_documents_on_candidate_assignment_id"
    t.index ["checked_by_id"], name: "index_candidate_documents_on_checked_by_id"
    t.index ["document_type_id", "superseded_at", "expires_on"], name: "index_candidate_documents_on_type_state_expiry", where: "(issued_on IS NOT NULL)"
    t.index ["document_type_id"], name: "index_candidate_documents_on_document_type_id"
    t.index ["public_id"], name: "index_candidate_documents_on_public_id", unique: true
    t.index ["uploaded_by_id"], name: "index_candidate_documents_on_uploaded_by_id"
    t.index ["verified_by_id"], name: "index_candidate_documents_on_verified_by_id"
    t.check_constraint "(checked_at IS NULL) = (checked_by_id IS NULL)", name: "candidate_documents_checked_consistency"
    t.check_constraint "(status_code::text = ANY (ARRAY['uploaded'::character varying::text, 'under_verification'::character varying::text])) AND verified_by_id IS NULL AND verified_at IS NULL AND rejection_reason IS NULL AND NOT rejected_automatically OR status_code::text = 'verified'::text AND verified_by_id IS NOT NULL AND verified_at IS NOT NULL AND rejection_reason IS NULL AND NOT rejected_automatically OR status_code::text = 'rejected'::text AND verified_at IS NOT NULL AND rejection_reason IS NOT NULL AND (verified_by_id IS NOT NULL OR rejected_automatically)", name: "candidate_documents_status_consistency"
    t.check_constraint "next_of_kin_relation IS NULL OR (next_of_kin_relation::text = ANY (ARRAY['father'::character varying::text, 'mother'::character varying::text, 'brother'::character varying::text, 'wife'::character varying::text, 'son'::character varying::text, 'unmarried_sister'::character varying::text, 'unmarried_daughter'::character varying::text]))", name: "candidate_documents_next_of_kin_relation_known"
    t.check_constraint "status_code::text = ANY (ARRAY['uploaded'::character varying::text, 'under_verification'::character varying::text, 'verified'::character varying::text, 'rejected'::character varying::text])", name: "candidate_documents_status_code"
  end

  create_table "candidate_flight_details", force: :cascade do |t|
    t.string "airline", null: false
    t.bigint "candidate_assignment_id", null: false
    t.bigint "candidate_stage_history_id", null: false
    t.datetime "created_at", null: false
    t.datetime "flight_departure_at", null: false
    t.string "flight_number", null: false
    t.date "mobilized_on"
    t.bigint "mobilized_recorded_by_id"
    t.bigint "mobilized_stage_history_id"
    t.string "public_id", null: false
    t.bigint "recorded_by_id", null: false
    t.string "sector"
    t.datetime "updated_at", null: false
    t.datetime "boarding_pass_uploaded_at"
    t.string "boarding_pass_check"
    t.jsonb "boarding_pass_check_signals", default: {}, null: false
    t.string "boarding_pass_seat", limit: 8
    t.datetime "boarding_pass_checked_at"
    t.datetime "boarding_pass_rejected_at"
    t.bigint "boarding_pass_rejected_by_id"
    t.string "boarding_pass_rejection_reason", limit: 500
    t.index ["boarding_pass_rejected_by_id"], name: "index_candidate_flight_details_on_boarding_pass_rejected_by_id"
    t.index ["boarding_pass_uploaded_at"], name: "index_candidate_flight_details_on_boarding_pass_uploaded_at"
    t.index ["candidate_assignment_id"], name: "index_candidate_flight_details_on_candidate_assignment_id", unique: true
    t.index ["candidate_stage_history_id"], name: "index_candidate_flight_details_on_candidate_stage_history_id", unique: true
    t.index ["flight_departure_at"], name: "index_candidate_flight_details_on_flight_departure_at"
    t.index ["mobilized_on"], name: "index_candidate_flight_details_on_mobilized_on"
    t.index ["mobilized_recorded_by_id"], name: "index_candidate_flight_details_on_mobilized_recorded_by_id"
    t.index ["mobilized_stage_history_id"], name: "index_candidate_flight_details_on_mobilized_stage_history_id", unique: true
    t.index ["public_id"], name: "index_candidate_flight_details_on_public_id", unique: true
    t.index ["recorded_by_id"], name: "index_candidate_flight_details_on_recorded_by_id"
    t.check_constraint "boarding_pass_check IS NULL OR (boarding_pass_check::text = ANY (ARRAY['pending'::character varying::text, 'matched'::character varying::text, 'needs_review'::character varying::text, 'not_boarding_pass'::character varying::text, 'unavailable'::character varying::text]))", name: "candidate_flight_details_boarding_pass_check_values"
    t.check_constraint "boarding_pass_rejected_at IS NULL AND boarding_pass_rejected_by_id IS NULL AND boarding_pass_rejection_reason IS NULL OR boarding_pass_rejected_at IS NOT NULL AND boarding_pass_rejected_by_id IS NOT NULL AND boarding_pass_rejection_reason IS NOT NULL", name: "candidate_flight_details_boarding_pass_rejection_consistent"
    t.check_constraint "mobilized_on IS NULL AND mobilized_stage_history_id IS NULL AND mobilized_recorded_by_id IS NULL OR mobilized_on IS NOT NULL AND mobilized_stage_history_id IS NOT NULL AND mobilized_recorded_by_id IS NOT NULL", name: "candidate_flight_details_mobilization_fields_consistent"
    t.check_constraint "mobilized_on IS NULL OR mobilized_on >= flight_departure_at::date", name: "candidate_flight_details_mobilized_on_sequence"
    t.check_constraint "public_id::text ~ '^[0-9a-f-]{36}$'::text", name: "candidate_flight_details_public_id_format"
  end

  create_table "candidate_import_batches", force: :cascade do |t|
    t.integer "accepted_rows", default: 0, null: false
    t.bigint "actor_id", null: false
    t.datetime "committed_at"
    t.integer "committed_rows", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "enqueued_at"
    t.string "error_code"
    t.datetime "expires_at", null: false
    t.datetime "failed_at"
    t.string "file_fingerprint", null: false
    t.integer "imported_rows", default: 0, null: false
    t.datetime "invalidated_at"
    t.text "preflight_payload"
    t.datetime "processed_at"
    t.string "public_id", null: false
    t.integer "rejected_rows", default: 0, null: false
    t.string "request_id"
    t.integer "skipped_rows", default: 0, null: false
    t.string "source_filename", null: false
    t.string "status", default: "awaiting_confirmation", null: false
    t.string "template_version", null: false
    t.string "token_digest", null: false
    t.integer "total_rows", default: 0, null: false
    t.datetime "updated_at", null: false
    t.integer "warning_count", default: 0, null: false
    t.bigint "campaign_id"
    t.index ["actor_id", "created_at"], name: "index_candidate_import_batches_on_actor_id_and_created_at"
    t.index ["actor_id"], name: "index_candidate_import_batches_on_actor_id"
    t.index ["campaign_id"], name: "index_candidate_import_batches_on_campaign_id"
    t.index ["expires_at"], name: "index_candidate_import_batches_on_expires_at"
    t.index ["public_id"], name: "index_candidate_import_batches_on_public_id", unique: true
    t.index ["status", "created_at"], name: "index_candidate_import_batches_on_status_and_created_at"
    t.index ["template_version", "created_at"], name: "idx_on_template_version_created_at_2c61e1bc9f"
    t.index ["token_digest"], name: "index_candidate_import_batches_on_token_digest", unique: true
    t.check_constraint "status::text = ANY (ARRAY['awaiting_confirmation'::character varying::text, 'queued'::character varying::text, 'processing'::character varying::text, 'completed'::character varying::text, 'partial'::character varying::text, 'failed'::character varying::text, 'invalidated'::character varying::text])", name: "candidate_import_batches_status"
  end

  create_table "candidate_import_row_results", force: :cascade do |t|
    t.bigint "candidate_import_batch_id", null: false
    t.datetime "created_at", null: false
    t.string "error_code"
    t.string "error_field"
    t.integer "row_number", null: false
    t.string "status", null: false
    t.datetime "updated_at", null: false
    t.string "error_value"
    t.index ["candidate_import_batch_id", "row_number"], name: "index_import_row_results_on_batch_and_row", unique: true
    t.index ["candidate_import_batch_id"], name: "idx_on_candidate_import_batch_id_3bd4f60271"
    t.check_constraint "status::text = ANY (ARRAY['accepted'::character varying::text, 'rejected'::character varying::text, 'skipped'::character varying::text, 'committed'::character varying::text])", name: "candidate_import_row_results_status"
  end

  create_table "candidate_medical_results", force: :cascade do |t|
    t.bigint "candidate_assignment_id", null: false
    t.bigint "candidate_stage_history_id"
    t.datetime "created_at", null: false
    t.text "note"
    t.string "outcome_code", null: false
    t.string "public_id", null: false
    t.bigint "recorded_by_id", null: false
    t.date "result_date", null: false
    t.datetime "updated_at", null: false
    t.index ["candidate_assignment_id", "created_at"], name: "index_medical_results_on_assignment_and_created_at"
    t.index ["candidate_assignment_id"], name: "index_candidate_medical_results_on_candidate_assignment_id"
    t.index ["candidate_stage_history_id"], name: "index_candidate_medical_results_on_candidate_stage_history_id", unique: true
    t.index ["public_id"], name: "index_candidate_medical_results_on_public_id", unique: true
    t.index ["recorded_by_id"], name: "index_candidate_medical_results_on_recorded_by_id"
    t.check_constraint "outcome_code::text = ANY (ARRAY['fit'::character varying::text, 'unfit'::character varying::text, 'not_required'::character varying::text])", name: "candidate_medical_results_outcome_code_values"
  end

  create_table "candidate_notification_settings", force: :cascade do |t|
    t.string "message_code", null: false
    t.boolean "in_app_enabled", null: false
    t.boolean "push_enabled", null: false
    t.string "title_en"
    t.string "title_ur"
    t.text "body_en"
    t.text "body_ur"
    t.text "plain_body_en"
    t.text "plain_body_ur"
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["message_code"], name: "index_candidate_notification_settings_on_message_code", unique: true
    t.index ["updated_by_id"], name: "index_candidate_notification_settings_on_updated_by_id"
  end

  create_table "candidate_notifications", force: :cascade do |t|
    t.string "public_id", null: false
    t.bigint "candidate_id", null: false
    t.bigint "candidate_assignment_id", null: false
    t.string "message_code", null: false
    t.string "dedupe_key", null: false
    t.jsonb "variables", default: {}, null: false
    t.datetime "read_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "pushed_at"
    t.boolean "listed", default: true, null: false
    t.bigint "app_announcement_id"
    t.index ["app_announcement_id"], name: "index_candidate_notifications_on_app_announcement_id", where: "(app_announcement_id IS NOT NULL)"
    t.index ["candidate_assignment_id"], name: "index_candidate_notifications_on_candidate_assignment_id"
    t.index ["candidate_id", "created_at"], name: "index_candidate_notifications_on_candidate_id_and_created_at"
    t.index ["candidate_id"], name: "index_candidate_notifications_unread", where: "(read_at IS NULL)"
    t.index ["dedupe_key"], name: "index_candidate_notifications_on_dedupe_key", unique: true
    t.index ["public_id"], name: "index_candidate_notifications_on_public_id", unique: true
  end

  create_table "candidate_otp_challenges", force: :cascade do |t|
    t.integer "attempts", default: 0, null: false
    t.bigint "candidate_id"
    t.string "cnic", null: false
    t.string "code_digest", null: false
    t.datetime "consumed_at"
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.string "requested_ip"
    t.datetime "updated_at", null: false
    t.bigint "sent_by_id"
    t.index ["candidate_id"], name: "index_candidate_otp_challenges_on_candidate_id"
    t.index ["cnic", "created_at"], name: "index_candidate_otp_challenges_on_cnic_and_created_at"
    t.index ["sent_by_id"], name: "index_candidate_otp_challenges_on_sent_by_id"
    t.check_constraint "attempts >= 0", name: "candidate_otp_challenges_attempts_range"
  end

  create_table "candidate_protection_records", force: :cascade do |t|
    t.date "appeared_on"
    t.datetime "appeared_recorded_at"
    t.bigint "appeared_recorded_by_id"
    t.bigint "candidate_assignment_id", null: false
    t.datetime "created_at", null: false
    t.date "protected_on"
    t.string "public_id", null: false
    t.bigint "ready_recorded_by_id"
    t.datetime "ready_to_fly_at"
    t.datetime "updated_at", null: false
    t.index ["appeared_on"], name: "index_candidate_protection_records_on_appeared_on"
    t.index ["appeared_recorded_by_id"], name: "index_candidate_protection_records_on_appeared_recorded_by_id"
    t.index ["candidate_assignment_id"], name: "index_candidate_protection_records_on_candidate_assignment_id", unique: true
    t.index ["public_id"], name: "index_candidate_protection_records_on_public_id", unique: true
    t.index ["ready_recorded_by_id"], name: "index_candidate_protection_records_on_ready_recorded_by_id"
    t.index ["ready_to_fly_at"], name: "index_candidate_protection_records_on_ready_to_fly_at"
    t.check_constraint "appeared_on IS NULL AND appeared_recorded_at IS NULL AND appeared_recorded_by_id IS NULL OR appeared_on IS NOT NULL AND appeared_recorded_at IS NOT NULL AND appeared_recorded_by_id IS NOT NULL", name: "candidate_protection_records_appearance_fields_consistent"
    t.check_constraint "protected_on IS NULL AND ready_to_fly_at IS NULL AND ready_recorded_by_id IS NULL OR protected_on IS NOT NULL AND ready_to_fly_at IS NOT NULL AND ready_recorded_by_id IS NOT NULL", name: "candidate_protection_records_ready_fields_consistent"
    t.check_constraint "protected_on IS NULL OR appeared_on IS NOT NULL", name: "candidate_protection_records_ready_requires_appearance"
    t.check_constraint "public_id::text ~ '^[0-9a-f-]{36}$'::text", name: "candidate_protection_records_public_id_format"
  end

  create_table "candidate_push_devices", force: :cascade do |t|
    t.bigint "candidate_session_id", null: false
    t.string "token", null: false
    t.string "platform", null: false
    t.string "endpoint_arn"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "locale"
    t.index ["candidate_session_id"], name: "index_candidate_push_devices_on_candidate_session_id", unique: true
    t.index ["token"], name: "index_candidate_push_devices_on_token", unique: true
  end

  create_table "candidate_qvc_attempts", force: :cascade do |t|
    t.date "appointment_date", null: false
    t.integer "attempt_number", null: false
    t.bigint "candidate_assignment_id", null: false
    t.datetime "created_at", null: false
    t.text "internal_note"
    t.boolean "no_show", default: false, null: false
    t.string "outcome_code"
    t.datetime "outcome_recorded_at"
    t.bigint "outcome_recorded_by_id"
    t.string "public_id", null: false
    t.bigint "scheduled_by_id", null: false
    t.datetime "updated_at", null: false
    t.string "center_name"
    t.text "center_address"
    t.string "appointment_time"
    t.index ["candidate_assignment_id", "appointment_date"], name: "index_qvc_attempts_on_assignment_and_appointment_date"
    t.index ["candidate_assignment_id", "attempt_number"], name: "index_qvc_attempts_on_assignment_and_attempt_number", unique: true
    t.index ["candidate_assignment_id"], name: "index_qvc_attempts_on_assignment_when_open", unique: true, where: "(outcome_recorded_at IS NULL)"
    t.index ["no_show"], name: "index_candidate_qvc_attempts_on_no_show"
    t.index ["outcome_code"], name: "index_candidate_qvc_attempts_on_outcome_code"
    t.index ["outcome_recorded_at"], name: "index_candidate_qvc_attempts_on_outcome_recorded_at"
    t.index ["outcome_recorded_by_id"], name: "index_candidate_qvc_attempts_on_outcome_recorded_by_id"
    t.index ["public_id"], name: "index_candidate_qvc_attempts_on_public_id", unique: true
    t.index ["scheduled_by_id"], name: "index_candidate_qvc_attempts_on_scheduled_by_id"
    t.check_constraint "NOT (no_show = true AND outcome_code IS NOT NULL)", name: "candidate_qvc_attempts_no_show_outcome_exclusive"
    t.check_constraint "appointment_time IS NULL OR appointment_time::text ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'::text", name: "candidate_qvc_attempts_time_format"
    t.check_constraint "attempt_number > 0", name: "candidate_qvc_attempts_attempt_number_positive"
    t.check_constraint "outcome_code IS NULL AND no_show = false AND outcome_recorded_at IS NULL AND outcome_recorded_by_id IS NULL OR (outcome_code IS NOT NULL OR no_show = true) AND outcome_recorded_at IS NOT NULL AND outcome_recorded_by_id IS NOT NULL", name: "candidate_qvc_attempts_outcome_fields_consistent"
    t.check_constraint "outcome_code IS NULL OR (outcome_code::text = ANY (ARRAY['approved'::text, 're_medical'::text, 'rejected'::text]))", name: "candidate_qvc_attempts_outcome_code_values"
    t.check_constraint "public_id::text ~ '^[0-9a-f-]{36}$'::text", name: "candidate_qvc_attempts_public_id_format"
  end

  create_table "candidate_refresh_tokens", force: :cascade do |t|
    t.bigint "candidate_session_id", null: false
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.bigint "replaced_by_id"
    t.datetime "revoked_at"
    t.datetime "rotated_at"
    t.string "token_digest", null: false
    t.datetime "updated_at", null: false
    t.index ["candidate_session_id"], name: "index_candidate_refresh_tokens_on_candidate_session_id"
    t.index ["expires_at"], name: "index_candidate_refresh_tokens_on_expires_at"
    t.index ["replaced_by_id"], name: "index_candidate_refresh_tokens_on_replaced_by_id"
    t.index ["token_digest"], name: "index_candidate_refresh_tokens_on_token_digest", unique: true
  end

  create_table "candidate_sessions", force: :cascade do |t|
    t.bigint "candidate_id", null: false
    t.datetime "created_at", null: false
    t.string "ip_address"
    t.string "jti", null: false
    t.datetime "last_seen_at"
    t.string "public_id", null: false
    t.datetime "revoked_at"
    t.datetime "updated_at", null: false
    t.string "user_agent"
    t.index ["candidate_id", "revoked_at"], name: "index_candidate_sessions_on_candidate_id_and_revoked_at"
    t.index ["candidate_id"], name: "index_candidate_sessions_on_candidate_id"
    t.index ["jti"], name: "index_candidate_sessions_on_jti", unique: true
    t.index ["public_id"], name: "index_candidate_sessions_on_public_id", unique: true
  end

  create_table "candidate_sms_deliveries", force: :cascade do |t|
    t.string "public_id", null: false
    t.bigint "candidate_id", null: false
    t.bigint "candidate_assignment_id", null: false
    t.string "message_code", null: false
    t.string "dedupe_key", null: false
    t.string "locale", null: false
    t.jsonb "variables", default: {}, null: false
    t.string "status", default: "pending", null: false
    t.string "error_code"
    t.string "provider_reference"
    t.datetime "sent_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "sent_by_id"
    t.bigint "bulk_sms_batch_id"
    t.index ["bulk_sms_batch_id"], name: "index_candidate_sms_deliveries_on_bulk_sms_batch_id"
    t.index ["candidate_assignment_id"], name: "index_candidate_sms_deliveries_on_candidate_assignment_id"
    t.index ["candidate_id"], name: "index_candidate_sms_deliveries_on_candidate_id"
    t.index ["dedupe_key"], name: "index_candidate_sms_deliveries_on_dedupe_key", unique: true
    t.index ["public_id"], name: "index_candidate_sms_deliveries_on_public_id", unique: true
    t.index ["sent_by_id"], name: "index_candidate_sms_deliveries_on_sent_by_id"
    t.index ["status"], name: "index_candidate_sms_deliveries_on_status"
    t.check_constraint "locale::text = ANY (ARRAY['en'::character varying::text, 'ur'::character varying::text])", name: "candidate_sms_deliveries_locale_values"
    t.check_constraint "status::text = ANY (ARRAY['pending'::character varying::text, 'sent'::character varying::text, 'failed'::character varying::text, 'skipped'::character varying::text])", name: "candidate_sms_deliveries_status_values"
  end

  create_table "candidate_stage_histories", force: :cascade do |t|
    t.bigint "actor_id"
    t.bigint "candidate_assignment_id", null: false
    t.datetime "created_at", null: false
    t.bigint "from_mobilization_process_stage_id"
    t.integer "from_position"
    t.string "from_stage_code"
    t.string "from_stage_name_en"
    t.string "from_stage_name_ur"
    t.bigint "from_workflow_stage_id"
    t.jsonb "metadata", default: {}, null: false
    t.bigint "mobilization_process_id", null: false
    t.text "note"
    t.datetime "occurred_at", null: false
    t.integer "position", null: false
    t.string "reason_code"
    t.string "stage_code", null: false
    t.string "stage_name_en", null: false
    t.string "stage_name_ur", null: false
    t.bigint "to_mobilization_process_stage_id", null: false
    t.bigint "to_workflow_stage_id", null: false
    t.datetime "updated_at", null: false
    t.index ["actor_id"], name: "index_candidate_stage_histories_on_actor_id"
    t.index ["candidate_assignment_id", "occurred_at"], name: "index_candidate_stage_histories_on_assignment_and_occurred_at"
    t.index ["candidate_assignment_id", "to_workflow_stage_id"], name: "index_stage_histories_on_assignment_and_destination_stage", unique: true
    t.index ["candidate_assignment_id"], name: "index_candidate_stage_histories_on_candidate_assignment_id"
    t.index ["from_mobilization_process_stage_id"], name: "idx_on_from_mobilization_process_stage_id_aa34c44ace"
    t.index ["from_workflow_stage_id", "occurred_at"], name: "index_candidate_stage_histories_on_from_stage_and_occurred_at"
    t.index ["from_workflow_stage_id"], name: "index_candidate_stage_histories_on_from_workflow_stage_id"
    t.index ["mobilization_process_id"], name: "index_candidate_stage_histories_on_mobilization_process_id"
    t.index ["to_mobilization_process_stage_id"], name: "idx_on_to_mobilization_process_stage_id_26a7ed9b21"
    t.index ["to_workflow_stage_id", "occurred_at"], name: "index_candidate_stage_histories_on_to_stage_and_occurred_at"
    t.index ["to_workflow_stage_id"], name: "index_candidate_stage_histories_on_to_workflow_stage_id"
    t.check_constraint "from_workflow_stage_id IS NULL OR from_workflow_stage_id <> to_workflow_stage_id", name: "candidate_stage_histories_distinct_transition"
    t.check_constraint "reason_code IS NULL OR reason_code::text ~ '^[a-z0-9_]+$'::text", name: "candidate_stage_histories_reason_code_format"
  end

  create_table "candidate_stage_history_corrections", force: :cascade do |t|
    t.bigint "candidate_stage_history_id", null: false
    t.jsonb "details", default: {}, null: false
    t.bigint "updated_by_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["candidate_stage_history_id"], name: "idx_on_candidate_stage_history_id_2eb66fd208", unique: true
    t.index ["updated_by_id"], name: "index_candidate_stage_history_corrections_on_updated_by_id"
  end

  create_table "candidate_visa_decisions", force: :cascade do |t|
    t.bigint "candidate_assignment_id", null: false
    t.bigint "candidate_stage_history_id"
    t.datetime "created_at", null: false
    t.date "decision_date", null: false
    t.string "outcome_code", null: false
    t.string "public_id", null: false
    t.bigint "recorded_by_id", null: false
    t.string "rejection_reason_code"
    t.datetime "updated_at", null: false
    t.index ["candidate_assignment_id", "created_at"], name: "index_visa_decisions_on_assignment_and_created_at"
    t.index ["candidate_stage_history_id"], name: "index_candidate_visa_decisions_on_candidate_stage_history_id", unique: true
    t.index ["outcome_code"], name: "index_candidate_visa_decisions_on_outcome_code"
    t.index ["public_id"], name: "index_candidate_visa_decisions_on_public_id", unique: true
    t.index ["recorded_by_id"], name: "index_candidate_visa_decisions_on_recorded_by_id"
    t.check_constraint "outcome_code::text = 'issued'::text AND rejection_reason_code IS NULL OR outcome_code::text = 'rejected'::text AND rejection_reason_code IS NOT NULL", name: "candidate_visa_decisions_rejection_reason_consistent"
    t.check_constraint "outcome_code::text = ANY (ARRAY['issued'::text, 'rejected'::text])", name: "candidate_visa_decisions_outcome_code_values"
    t.check_constraint "public_id::text ~ '^[0-9a-f-]{36}$'::text", name: "candidate_visa_decisions_public_id_format"
  end

  create_table "candidate_workflow_events", force: :cascade do |t|
    t.bigint "actor_id"
    t.bigint "candidate_assignment_id", null: false
    t.bigint "candidate_id", null: false
    t.bigint "candidate_stage_history_id", null: false
    t.datetime "created_at", null: false
    t.string "event_code", null: false
    t.datetime "occurred_at", null: false
    t.jsonb "payload", default: {}, null: false
    t.datetime "published_at"
    t.string "request_id", null: false
    t.datetime "updated_at", null: false
    t.index ["actor_id"], name: "index_candidate_workflow_events_on_actor_id"
    t.index ["candidate_assignment_id", "occurred_at"], name: "index_workflow_events_on_assignment_and_occurred_at"
    t.index ["candidate_assignment_id"], name: "index_candidate_workflow_events_on_candidate_assignment_id"
    t.index ["candidate_id"], name: "index_candidate_workflow_events_on_candidate_id"
    t.index ["candidate_stage_history_id", "event_code"], name: "index_workflow_events_on_history_and_event_code", unique: true
    t.index ["candidate_stage_history_id"], name: "index_candidate_workflow_events_on_candidate_stage_history_id"
    t.index ["event_code"], name: "index_candidate_workflow_events_on_event_code"
    t.check_constraint "event_code::text ~ '^[a-z0-9_]+$'::text", name: "candidate_workflow_events_event_code_format"
  end

  create_table "candidates", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.string "cnic", null: false
    t.datetime "created_at", null: false
    t.bigint "created_by_id", null: false
    t.string "full_name", null: false
    t.string "mobile_number", null: false
    t.string "next_of_kin_cnic"
    t.string "next_of_kin_mobile_number"
    t.string "next_of_kin_name"
    t.string "next_of_kin_relationship"
    t.string "passport_number"
    t.string "preferred_locale"
    t.string "public_id", null: false
    t.string "source_code", null: false
    t.string "status_code", default: "registered", null: false
    t.datetime "updated_at", null: false
    t.string "profile_photo_status"
    t.datetime "profile_photo_reviewed_at"
    t.bigint "profile_photo_reviewed_by_id"
    t.string "email"
    t.string "sms_sender", default: "masking", null: false
    t.index ["cnic"], name: "index_candidates_on_cnic", unique: true
    t.index ["created_by_id", "created_at"], name: "index_candidates_on_created_by_id_and_created_at"
    t.index ["created_by_id"], name: "index_candidates_on_created_by_id"
    t.index ["mobile_number"], name: "index_candidates_on_mobile_number_unique", unique: true
    t.index ["passport_number"], name: "index_candidates_on_passport_number", unique: true, where: "(passport_number IS NOT NULL)"
    t.index ["profile_photo_reviewed_by_id"], name: "index_candidates_on_profile_photo_reviewed_by_id"
    t.index ["public_id"], name: "index_candidates_on_public_id", unique: true
    t.check_constraint "mobile_number::text ~ '^\\+?\\d{10,15}$'::text", name: "candidates_mobile_number_format"
    t.check_constraint "next_of_kin_mobile_number IS NULL OR next_of_kin_mobile_number::text ~ '^\\+?\\d{10,15}$'::text", name: "candidates_next_of_kin_mobile_number_format"
    t.check_constraint "preferred_locale::text = ANY (ARRAY['en'::character varying::text, 'ur'::character varying::text])", name: "candidates_preferred_locale"
    t.check_constraint "profile_photo_status IS NULL OR (profile_photo_status::text = ANY (ARRAY['pending'::character varying::text, 'approved'::character varying::text, 'rejected'::character varying::text]))", name: "candidates_profile_photo_status"
    t.check_constraint "sms_sender::text = ANY (ARRAY['masking'::character varying::text, 'short_code'::character varying::text])", name: "candidates_sms_sender_check"
    t.check_constraint "source_code::text = ANY (ARRAY['admin_ui'::character varying::text, 'csv_import'::character varying::text])", name: "candidates_source_code"
    t.check_constraint "status_code::text ~ '^[a-z0-9_]+$'::text", name: "candidates_status_code_format"
  end

  create_table "communications", force: :cascade do |t|
    t.bigint "candidate_assignment_id"
    t.string "channel_code", null: false
    t.datetime "created_at", null: false
    t.datetime "delivered_at"
    t.string "direction_code", null: false
    t.string "error_code"
    t.datetime "failed_at"
    t.bigint "initiated_by_id"
    t.string "locale", default: "en", null: false
    t.string "provider_reference"
    t.string "public_id", null: false
    t.string "recipient_masked"
    t.datetime "sent_at"
    t.string "status_code", null: false
    t.string "template_code"
    t.datetime "updated_at", null: false
    t.index ["candidate_assignment_id", "channel_code", "created_at"], name: "index_communications_on_assignment_channel_created_at"
    t.index ["candidate_assignment_id"], name: "index_communications_on_candidate_assignment_id"
    t.index ["initiated_by_id"], name: "index_communications_on_initiated_by_id"
    t.index ["provider_reference"], name: "index_communications_on_provider_reference"
    t.index ["public_id"], name: "index_communications_on_public_id", unique: true
    t.check_constraint "channel_code::text ~ '^[a-z0-9_]+$'::text", name: "communications_channel_code_format"
    t.check_constraint "direction_code::text = ANY (ARRAY['inbound'::character varying::text, 'outbound'::character varying::text])", name: "communications_direction_code"
    t.check_constraint "error_code IS NULL OR error_code::text ~ '^[a-z0-9_]+$'::text", name: "communications_error_code_format"
    t.check_constraint "locale::text = ANY (ARRAY['en'::character varying::text, 'ur'::character varying::text])", name: "communications_locale"
    t.check_constraint "status_code::text ~ '^[a-z0-9_]+$'::text", name: "communications_status_code_format"
    t.check_constraint "template_code IS NULL OR template_code::text ~ '^[a-z0-9_]+$'::text", name: "communications_template_code_format"
  end

  create_table "countries", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.string "code", null: false
    t.datetime "created_at", null: false
    t.string "name_en", null: false
    t.string "name_ur", null: false
    t.datetime "updated_at", null: false
    t.string "import_aliases", default: [], null: false, array: true
    t.index ["code"], name: "index_countries_on_code", unique: true
    t.check_constraint "code::text ~ '^[a-z0-9_]+$'::text", name: "countries_code_format"
  end

  create_table "crafts", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.string "code", null: false
    t.datetime "created_at", null: false
    t.boolean "is_driver", default: false, null: false
    t.string "name_en", null: false
    t.string "name_ur", null: false
    t.datetime "updated_at", null: false
    t.string "import_aliases", default: [], null: false, array: true
    t.index ["code"], name: "index_crafts_on_code", unique: true
    t.check_constraint "code::text ~ '^[a-z0-9_]+$'::text", name: "crafts_code_format"
  end

  create_table "document_approval_batch_items", force: :cascade do |t|
    t.bigint "document_approval_batch_id", null: false
    t.bigint "candidate_id", null: false
    t.bigint "candidate_assignment_id", null: false
    t.integer "position", null: false
    t.string "status", default: "queued", null: false
    t.string "skip_reason"
    t.string "stage_code"
    t.datetime "processed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["candidate_assignment_id"], name: "index_document_approval_batch_items_on_candidate_assignment_id"
    t.index ["candidate_id"], name: "index_document_approval_batch_items_on_candidate_id"
    t.index ["document_approval_batch_id", "candidate_id"], name: "index_document_approval_items_on_batch_candidate", unique: true
    t.index ["document_approval_batch_id", "position"], name: "index_document_approval_items_on_batch_position"
    t.check_constraint "(status::text = 'skipped'::text) = (skip_reason IS NOT NULL)", name: "document_approval_batch_items_skip_reason"
    t.check_constraint "status::text = ANY (ARRAY['queued'::character varying, 'approved'::character varying, 'skipped'::character varying]::text[])", name: "document_approval_batch_items_status"
  end

  create_table "document_approval_batches", force: :cascade do |t|
    t.string "public_id", null: false
    t.bigint "created_by_id", null: false
    t.bigint "campaign_id"
    t.jsonb "evidence", default: {}, null: false
    t.string "status", default: "queued", null: false
    t.integer "candidate_count", null: false
    t.integer "approved_count", default: 0, null: false
    t.integer "skipped_count", default: 0, null: false
    t.string "request_id", null: false
    t.datetime "started_at"
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["campaign_id"], name: "index_document_approval_batches_on_campaign_id"
    t.index ["created_by_id"], name: "index_document_approval_batches_on_created_by_id"
    t.index ["public_id"], name: "index_document_approval_batches_on_public_id", unique: true
    t.check_constraint "approved_count >= 0 AND skipped_count >= 0 AND (approved_count + skipped_count) <= candidate_count", name: "document_approval_batches_counts"
    t.check_constraint "candidate_count >= 1 AND candidate_count <= 500", name: "document_approval_batches_candidate_count"
    t.check_constraint "status::text = ANY (ARRAY['queued'::character varying, 'running'::character varying, 'completed'::character varying]::text[])", name: "document_approval_batches_status"
  end

  create_table "document_extractions", force: :cascade do |t|
    t.bigint "candidate_document_id", null: false
    t.decimal "confidence_expires_on", precision: 5, scale: 2
    t.decimal "confidence_issued_on", precision: 5, scale: 2
    t.datetime "created_at", null: false
    t.text "error_message"
    t.datetime "extracted_at"
    t.date "extracted_expires_on"
    t.date "extracted_issued_on"
    t.string "provider", null: false
    t.jsonb "raw_response", default: {}, null: false
    t.string "status", default: "pending", null: false
    t.datetime "updated_at", null: false
    t.string "identity_check"
    t.index ["candidate_document_id"], name: "index_document_extractions_on_active_attempt", unique: true, where: "((status)::text = ANY (ARRAY[('pending'::character varying)::text, ('succeeded'::character varying)::text]))"
    t.index ["candidate_document_id"], name: "index_document_extractions_on_candidate_document_id"
    t.check_constraint "identity_check IS NULL OR (identity_check::text = ANY (ARRAY['identity_document'::character varying::text, 'other_text'::character varying::text, 'no_text'::character varying::text]))", name: "document_extractions_identity_check"
    t.check_constraint "status::text = ANY (ARRAY['pending'::character varying::text, 'succeeded'::character varying::text, 'failed'::character varying::text])", name: "document_extractions_status"
  end

  create_table "document_requirements", force: :cascade do |t|
    t.string "accepted_content_types", default: ["application/pdf", "image/jpeg", "image/png"], null: false, array: true
    t.boolean "active", default: true, null: false
    t.string "allowed_side_codes", default: [], null: false, array: true
    t.boolean "combined_pdf_allowed", default: false, null: false
    t.bigint "country_id"
    t.bigint "craft_id"
    t.datetime "created_at", null: false
    t.integer "display_position", default: 100, null: false
    t.bigint "document_type_id", null: false
    t.boolean "driver_only", default: false, null: false
    t.text "instructions_en"
    t.text "instructions_ur"
    t.bigint "maximum_file_size", default: 5242880, null: false
    t.integer "maximum_files", default: 1, null: false
    t.integer "minimum_files", default: 1, null: false
    t.bigint "project_id"
    t.string "requirement_level", default: "required", null: false
    t.datetime "updated_at", null: false
    t.boolean "next_of_kin_spouse_only", default: false, null: false
    t.index "document_type_id, COALESCE(country_id, (0)::bigint), COALESCE(project_id, (0)::bigint), COALESCE(craft_id, (0)::bigint)", name: "index_document_requirements_on_unique_scope", unique: true
    t.index ["country_id"], name: "index_document_requirements_on_country_id"
    t.index ["craft_id"], name: "index_document_requirements_on_craft_id"
    t.index ["document_type_id"], name: "index_document_requirements_on_document_type_id"
    t.index ["project_id"], name: "index_document_requirements_on_project_id"
    t.check_constraint "maximum_file_size > 0", name: "document_requirements_maximum_file_size_positive"
    t.check_constraint "minimum_files >= 1 AND maximum_files >= minimum_files", name: "document_requirements_file_count_range"
    t.check_constraint "requirement_level::text = ANY (ARRAY['required'::character varying::text, 'optional'::character varying::text, 'not_applicable'::character varying::text])", name: "document_requirements_requirement_level"
  end

  create_table "document_types", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.string "code", null: false
    t.datetime "created_at", null: false
    t.string "name_en", null: false
    t.string "name_ur", null: false
    t.boolean "requires_expiry", default: false, null: false
    t.boolean "requires_number", default: false, null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_document_types_on_code", unique: true
    t.check_constraint "code::text ~ '^[a-z0-9_]+$'::text", name: "document_types_code_format"
  end

  create_table "flight_detail_settings", force: :cascade do |t|
    t.boolean "singleton_guard", default: true, null: false
    t.string "airline"
    t.string "flight_number"
    t.string "sector"
    t.date "departure_on"
    t.string "departure_time"
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["singleton_guard"], name: "index_flight_detail_settings_on_singleton_guard", unique: true
    t.index ["updated_by_id"], name: "index_flight_detail_settings_on_updated_by_id"
    t.check_constraint "departure_time IS NULL OR departure_time::text ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'::text", name: "flight_detail_settings_time_format"
  end

  create_table "idempotency_keys", force: :cascade do |t|
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.string "idempotency_scope", null: false
    t.string "key_digest", null: false
    t.string "request_fingerprint", null: false
    t.string "request_method", null: false
    t.string "request_path", null: false
    t.jsonb "response_payload"
    t.integer "response_status"
    t.string "status", default: "processing", null: false
    t.bigint "subject_id"
    t.string "subject_type"
    t.datetime "updated_at", null: false
    t.index "idempotency_scope, COALESCE(subject_type, '__global__'::character varying), COALESCE(subject_id, (0)::bigint), key_digest", name: "index_idempotency_keys_on_scope_subject_and_key", unique: true
    t.index ["expires_at"], name: "index_idempotency_keys_on_expires_at"
    t.index ["subject_type", "subject_id"], name: "index_idempotency_keys_on_subject"
    t.check_constraint "char_length(key_digest::text) = 64", name: "idempotency_keys_key_digest_length"
    t.check_constraint "request_method::text ~ '^[A-Z]+$'::text", name: "idempotency_keys_request_method_format"
    t.check_constraint "status::text = 'processing'::text AND response_status IS NULL AND response_payload IS NULL AND completed_at IS NULL OR status::text = 'completed'::text AND response_status IS NOT NULL AND response_payload IS NOT NULL AND completed_at IS NOT NULL", name: "idempotency_keys_response_consistency"
    t.check_constraint "status::text = ANY (ARRAY['processing'::character varying::text, 'completed'::character varying::text])", name: "idempotency_keys_status"
  end

  create_table "medical_appointment_settings", force: :cascade do |t|
    t.boolean "singleton_guard", default: true, null: false
    t.string "center_name"
    t.text "center_address"
    t.date "appointment_on"
    t.string "appointment_time"
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["singleton_guard"], name: "index_medical_appointment_settings_on_singleton_guard", unique: true
    t.index ["updated_by_id"], name: "index_medical_appointment_settings_on_updated_by_id"
    t.check_constraint "appointment_time IS NULL OR appointment_time::text ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'::text", name: "medical_appointment_settings_time_format"
  end

  create_table "mobilization_process_stages", force: :cascade do |t|
    t.string "action_type", default: "none", null: false
    t.jsonb "configuration", default: {}, null: false
    t.datetime "created_at", null: false
    t.bigint "mobilization_process_id", null: false
    t.integer "position", null: false
    t.boolean "required", default: true, null: false
    t.datetime "updated_at", null: false
    t.bigint "workflow_stage_id", null: false
    t.index ["mobilization_process_id", "position"], name: "index_process_stages_on_process_and_position", unique: true
    t.index ["mobilization_process_id", "workflow_stage_id"], name: "index_process_stages_on_process_and_stage", unique: true
    t.index ["mobilization_process_id"], name: "index_mobilization_process_stages_on_mobilization_process_id"
    t.index ["workflow_stage_id"], name: "index_mobilization_process_stages_on_workflow_stage_id"
    t.check_constraint "\"position\" > 0", name: "mobilization_process_stages_position_positive"
    t.check_constraint "action_type::text ~ '^[a-z0-9_]+$'::text", name: "mobilization_process_stages_action_type_format"
  end

  create_table "mobilization_processes", force: :cascade do |t|
    t.string "code", null: false
    t.bigint "country_id"
    t.datetime "created_at", null: false
    t.bigint "created_by_id"
    t.datetime "effective_from"
    t.datetime "effective_until"
    t.boolean "provisional", default: false, null: false
    t.datetime "published_at"
    t.bigint "published_by_id"
    t.string "status", default: "draft", null: false
    t.datetime "updated_at", null: false
    t.integer "version", null: false
    t.index ["code", "version"], name: "index_mobilization_processes_on_code_and_version", unique: true
    t.index ["country_id"], name: "index_mobilization_processes_on_country_id"
    t.index ["country_id"], name: "index_mobilization_processes_one_active_per_country", unique: true, where: "(((status)::text = 'active'::text) AND (country_id IS NOT NULL))"
    t.index ["created_by_id"], name: "index_mobilization_processes_on_created_by_id"
    t.index ["published_by_id"], name: "index_mobilization_processes_on_published_by_id"
    t.index ["status"], name: "index_mobilization_processes_one_active_common", unique: true, where: "(((status)::text = 'active'::text) AND (country_id IS NULL))"
    t.check_constraint "code::text ~ '^[a-z0-9_]+$'::text", name: "mobilization_processes_code_format"
    t.check_constraint "status::text = ANY (ARRAY['draft'::character varying::text, 'active'::character varying::text, 'retired'::character varying::text])", name: "mobilization_processes_status"
    t.check_constraint "version > 0", name: "mobilization_processes_version_positive"
  end

  create_table "onboarding_fee_settings", force: :cascade do |t|
    t.boolean "singleton_guard", default: true, null: false
    t.decimal "amount", precision: 10, scale: 2, null: false
    t.integer "lock_version", default: 0, null: false
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "kuickpay_voucher_fee", precision: 10, scale: 2, default: "0.0", null: false
    t.index ["singleton_guard"], name: "index_onboarding_fee_settings_on_singleton_guard", unique: true
    t.index ["updated_by_id"], name: "index_onboarding_fee_settings_on_updated_by_id"
    t.check_constraint "amount > 0::numeric", name: "onboarding_fee_positive"
    t.check_constraint "kuickpay_voucher_fee >= 0::numeric", name: "onboarding_fee_kuickpay_voucher_fee_not_negative"
    t.check_constraint "singleton_guard = true", name: "onboarding_fee_singleton"
  end

  create_table "payment_events", force: :cascade do |t|
    t.bigint "actor_id"
    t.bigint "candidate_assignment_id", null: false
    t.datetime "created_at", null: false
    t.string "event_key", null: false
    t.string "event_source", null: false
    t.string "event_type", null: false
    t.datetime "occurred_at", null: false
    t.jsonb "payload", default: {}, null: false
    t.bigint "payment_id", null: false
    t.datetime "processed_at"
    t.string "provider_code", null: false
    t.string "provider_order_id"
    t.string "provider_status_code"
    t.string "provider_transaction_id"
    t.string "request_id"
    t.datetime "updated_at", null: false
    t.index ["actor_id"], name: "index_payment_events_on_actor_id"
    t.index ["candidate_assignment_id", "occurred_at"], name: "index_payment_events_on_assignment_and_occurred_at"
    t.index ["candidate_assignment_id"], name: "index_payment_events_on_candidate_assignment_id"
    t.index ["payment_id"], name: "index_payment_events_on_payment_id"
    t.index ["provider_code", "event_key"], name: "index_payment_events_on_provider_code_and_event_key", unique: true
    t.check_constraint "event_source::text ~ '^[a-z0-9_]+$'::text", name: "payment_events_event_source_format"
    t.check_constraint "event_type::text ~ '^[a-z0-9_]+$'::text", name: "payment_events_event_type_format"
    t.check_constraint "provider_code::text ~ '^[a-z0-9_]+$'::text", name: "payment_events_provider_code_format"
  end

  create_table "payment_reconciliation_findings", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.jsonb "details", default: {}, null: false
    t.string "finding_code", null: false
    t.bigint "payment_id"
    t.bigint "payment_reconciliation_run_id", null: false
    t.string "public_id", null: false
    t.text "resolution_note"
    t.datetime "resolved_at"
    t.bigint "resolved_by_id"
    t.string "state_code", default: "open", null: false
    t.datetime "updated_at", null: false
    t.index ["payment_id"], name: "index_payment_reconciliation_findings_on_payment_id"
    t.index ["payment_reconciliation_run_id", "payment_id", "finding_code"], name: "idx_payment_reconciliation_findings_unique", unique: true
    t.index ["payment_reconciliation_run_id"], name: "idx_on_payment_reconciliation_run_id_d758d737f2"
    t.index ["public_id"], name: "index_payment_reconciliation_findings_on_public_id", unique: true
    t.index ["state_code", "created_at"], name: "idx_on_state_code_created_at_6b34810888"
  end

  create_table "payment_reconciliation_runs", force: :cascade do |t|
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.bigint "initiated_by_id"
    t.date "run_date", null: false
    t.datetime "started_at", null: false
    t.string "status_code", default: "processing", null: false
    t.jsonb "summary", default: {}, null: false
    t.datetime "updated_at", null: false
    t.index ["run_date"], name: "index_payment_reconciliation_runs_on_run_date", unique: true
  end

  create_table "payments", force: :cascade do |t|
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.bigint "candidate_assignment_id", null: false
    t.datetime "checkout_expires_at"
    t.string "checkout_url"
    t.datetime "created_at", null: false
    t.string "currency_code", null: false
    t.string "external_reference"
    t.datetime "last_provider_event_at"
    t.text "note"
    t.datetime "paid_at"
    t.string "payment_type_code", null: false
    t.string "provider_amount_payable"
    t.string "provider_code"
    t.string "provider_order_id"
    t.string "provider_request_signature"
    t.string "provider_request_timestamp"
    t.string "provider_response_code"
    t.string "provider_session_id"
    t.string "provider_status_code"
    t.string "provider_transaction_id"
    t.string "public_id", null: false
    t.bigint "recorded_by_id"
    t.string "status_code", null: false
    t.datetime "updated_at", null: false
    t.string "voucher_number"
    t.string "kuickpay_reference_number", limit: 40
    t.string "kuickpay_company_reference_number", limit: 40
    t.date "voucher_due_on"
    t.decimal "kuickpay_fee_amount", precision: 12, scale: 2, default: "0.0", null: false
    t.index ["candidate_assignment_id", "status_code", "created_at"], name: "index_payments_on_assignment_status_created_at"
    t.index ["candidate_assignment_id"], name: "index_payments_on_candidate_assignment_id"
    t.index ["external_reference"], name: "index_payments_on_external_reference", unique: true, where: "(external_reference IS NOT NULL)"
    t.index ["kuickpay_reference_number"], name: "index_payments_on_kuickpay_reference_number", where: "(kuickpay_reference_number IS NOT NULL)"
    t.index ["provider_order_id"], name: "index_payments_on_provider_order_id", unique: true
    t.index ["provider_session_id"], name: "index_payments_on_provider_session_id", unique: true
    t.index ["provider_transaction_id"], name: "index_payments_on_provider_transaction_id"
    t.index ["public_id"], name: "index_payments_on_public_id", unique: true
    t.index ["recorded_by_id"], name: "index_payments_on_recorded_by_id"
    t.index ["voucher_number"], name: "index_payments_on_voucher_number", where: "(voucher_number IS NOT NULL)"
    t.check_constraint "amount > 0::numeric", name: "payments_amount_positive"
    t.check_constraint "currency_code::text ~ '^[A-Z]{3}$'::text", name: "payments_currency_code_format"
    t.check_constraint "kuickpay_fee_amount >= 0::numeric AND kuickpay_fee_amount < amount", name: "payments_kuickpay_fee_amount_range"
    t.check_constraint "payment_type_code::text ~ '^[a-z0-9_]+$'::text", name: "payments_payment_type_code_format"
    t.check_constraint "provider_code IS NULL OR provider_code::text ~ '^[a-z0-9_]+$'::text", name: "payments_provider_code_format"
    t.check_constraint "status_code::text ~ '^[a-z0-9_]+$'::text", name: "payments_status_code_format"
  end

  create_table "permissions", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.string "code", null: false
    t.datetime "created_at", null: false
    t.boolean "system_defined", default: true, null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_permissions_on_code", unique: true
    t.check_constraint "code::text ~ '^[a-z0-9_]+$'::text", name: "permissions_code_format"
  end

  create_table "projects", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.string "code", null: false
    t.datetime "created_at", null: false
    t.string "name_en", null: false
    t.string "name_ur", null: false
    t.datetime "updated_at", null: false
    t.string "import_aliases", default: [], null: false, array: true
    t.index ["code"], name: "index_projects_on_code", unique: true
    t.check_constraint "code::text ~ '^[a-z0-9_]+$'::text", name: "projects_code_format"
  end

  create_table "push_permission_prompt_settings", force: :cascade do |t|
    t.boolean "singleton_guard", default: true, null: false
    t.boolean "show_prompt", default: true, null: false
    t.string "title_en", null: false
    t.string "title_ur", null: false
    t.text "body_en", null: false
    t.text "body_ur", null: false
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["singleton_guard"], name: "index_push_permission_prompt_settings_on_singleton_guard", unique: true
    t.index ["updated_by_id"], name: "index_push_permission_prompt_settings_on_updated_by_id"
  end

  create_table "qvc_appointment_settings", force: :cascade do |t|
    t.boolean "singleton_guard", default: true, null: false
    t.string "center_name"
    t.text "center_address"
    t.date "appointment_on"
    t.string "appointment_time"
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["singleton_guard"], name: "index_qvc_appointment_settings_on_singleton_guard", unique: true
    t.index ["updated_by_id"], name: "index_qvc_appointment_settings_on_updated_by_id"
    t.check_constraint "appointment_time IS NULL OR appointment_time::text ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'::text", name: "qvc_appointment_settings_time_format"
  end

  create_table "refresh_tokens", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.bigint "replaced_by_id"
    t.datetime "revoked_at"
    t.datetime "rotated_at"
    t.bigint "session_id", null: false
    t.string "token_digest", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_refresh_tokens_on_expires_at"
    t.index ["replaced_by_id"], name: "index_refresh_tokens_on_replaced_by_id"
    t.index ["session_id", "revoked_at", "rotated_at", "expires_at"], name: "index_refresh_tokens_on_active_lookup"
    t.index ["session_id"], name: "index_refresh_tokens_on_session_id"
    t.index ["token_digest"], name: "index_refresh_tokens_on_token_digest", unique: true
  end

  create_table "robocall_voices", force: :cascade do |t|
    t.string "public_id", null: false
    t.string "name_en", null: false
    t.string "name_ur"
    t.string "voice_id", null: false
    t.boolean "active", default: true, null: false
    t.bigint "created_by_id"
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "lower((name_en)::text)", name: "index_robocall_voices_on_lower_name_en", unique: true
    t.index ["created_by_id"], name: "index_robocall_voices_on_created_by_id"
    t.index ["public_id"], name: "index_robocall_voices_on_public_id", unique: true
    t.index ["updated_by_id"], name: "index_robocall_voices_on_updated_by_id"
    t.index ["voice_id"], name: "index_robocall_voices_on_voice_id", unique: true
  end

  create_table "role_module_levels", force: :cascade do |t|
    t.bigint "role_id", null: false
    t.bigint "access_module_id", null: false
    t.string "level", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["access_module_id"], name: "index_role_module_levels_on_access_module_id"
    t.index ["role_id", "access_module_id"], name: "index_role_module_levels_on_role_id_and_access_module_id", unique: true
    t.check_constraint "level::text = ANY (ARRAY['read'::character varying::text, 'write'::character varying::text, 'delete'::character varying::text, 'manage'::character varying::text])", name: "role_module_levels_level"
  end

  create_table "role_permissions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "permission_id", null: false
    t.bigint "role_id", null: false
    t.datetime "updated_at", null: false
    t.index ["permission_id"], name: "index_role_permissions_on_permission_id"
    t.index ["role_id", "permission_id"], name: "index_role_permissions_on_role_id_and_permission_id", unique: true
    t.index ["role_id"], name: "index_role_permissions_on_role_id"
  end

  create_table "roles", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.string "code", null: false
    t.datetime "created_at", null: false
    t.boolean "system_defined", default: true, null: false
    t.datetime "updated_at", null: false
    t.string "scope_kind", default: "all", null: false
    t.integer "rank", default: 0, null: false
    t.string "name_en"
    t.string "name_ur"
    t.index ["code"], name: "index_roles_on_code", unique: true
    t.index ["rank"], name: "index_roles_on_rank_when_active", unique: true, where: "(active AND (rank > 0))"
    t.check_constraint "code::text ~ '^[a-z0-9_]+$'::text", name: "roles_code_format"
    t.check_constraint "rank >= 0", name: "roles_rank_not_negative"
    t.check_constraint "scope_kind::text = ANY (ARRAY['all'::character varying::text, 'countries'::character varying::text, 'campaigns'::character varying::text])", name: "roles_scope_kind"
  end

  create_table "sessions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "ip_address"
    t.string "jti", null: false
    t.datetime "last_seen_at"
    t.string "public_id", null: false
    t.datetime "revoked_at"
    t.datetime "updated_at", null: false
    t.string "user_agent"
    t.bigint "user_id", null: false
    t.index ["jti"], name: "index_sessions_on_jti", unique: true
    t.index ["public_id"], name: "index_sessions_on_public_id", unique: true
    t.index ["user_id", "revoked_at"], name: "index_sessions_on_user_id_and_revoked_at"
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "sms_contact_deliveries", force: :cascade do |t|
    t.string "public_id", null: false
    t.bigint "sms_contact_id"
    t.bigint "bulk_sms_batch_id", null: false
    t.bigint "sent_by_id", null: false
    t.string "message_code", null: false
    t.string "locale", null: false
    t.jsonb "variables", default: {}, null: false
    t.string "status", default: "pending", null: false
    t.string "error_code"
    t.string "provider_reference"
    t.datetime "sent_at"
    t.string "dedupe_key", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["bulk_sms_batch_id"], name: "index_sms_contact_deliveries_on_bulk_sms_batch_id"
    t.index ["dedupe_key"], name: "index_sms_contact_deliveries_on_dedupe_key", unique: true
    t.index ["public_id"], name: "index_sms_contact_deliveries_on_public_id", unique: true
    t.index ["sent_by_id"], name: "index_sms_contact_deliveries_on_sent_by_id"
    t.index ["sms_contact_id", "message_code"], name: "idx_on_sms_contact_id_message_code_8e19c1bc47"
    t.index ["status"], name: "index_sms_contact_deliveries_on_status"
    t.check_constraint "locale::text = ANY (ARRAY['en'::character varying::text, 'ur'::character varying::text])", name: "sms_contact_deliveries_locale_values"
    t.check_constraint "status::text = ANY (ARRAY['pending'::character varying::text, 'sent'::character varying::text, 'failed'::character varying::text, 'skipped'::character varying::text])", name: "sms_contact_deliveries_status_values"
  end

  create_table "sms_contact_group_memberships", force: :cascade do |t|
    t.bigint "sms_contact_id", null: false
    t.bigint "sms_contact_group_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["sms_contact_group_id"], name: "index_sms_contact_group_memberships_on_sms_contact_group_id"
    t.index ["sms_contact_id", "sms_contact_group_id"], name: "index_sms_contact_memberships_unique", unique: true
  end

  create_table "sms_contact_groups", force: :cascade do |t|
    t.string "public_id", null: false
    t.string "name", null: false
    t.bigint "created_by_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "lower((name)::text)", name: "index_sms_contact_groups_on_lower_name", unique: true
    t.index ["created_by_id"], name: "index_sms_contact_groups_on_created_by_id"
    t.index ["public_id"], name: "index_sms_contact_groups_on_public_id", unique: true
  end

  create_table "sms_contact_import_rows", force: :cascade do |t|
    t.bigint "sms_contact_import_id", null: false
    t.bigint "sms_contact_id"
    t.integer "row_number", null: false
    t.string "mobile_number", null: false
    t.string "full_name"
    t.string "status", null: false
    t.string "error_code"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["sms_contact_id"], name: "index_sms_contact_import_rows_on_sms_contact_id"
    t.index ["sms_contact_import_id", "row_number"], name: "index_sms_contact_import_rows_unique", unique: true
    t.check_constraint "status::text = ANY (ARRAY['valid'::character varying::text, 'invalid'::character varying::text])", name: "sms_contact_import_rows_status_values"
  end

  create_table "sms_contact_imports", force: :cascade do |t|
    t.string "public_id", null: false
    t.bigint "created_by_id", null: false
    t.bigint "sms_contact_group_id"
    t.string "group_name", null: false
    t.string "source_filename", null: false
    t.integer "total_rows", default: 0, null: false
    t.integer "valid_rows", default: 0, null: false
    t.integer "invalid_rows", default: 0, null: false
    t.integer "new_contacts", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_sms_contact_imports_on_created_at"
    t.index ["created_by_id"], name: "index_sms_contact_imports_on_created_by_id"
    t.index ["public_id"], name: "index_sms_contact_imports_on_public_id", unique: true
    t.index ["sms_contact_group_id"], name: "index_sms_contact_imports_on_sms_contact_group_id"
  end

  create_table "sms_contacts", force: :cascade do |t|
    t.string "public_id", null: false
    t.string "mobile_number", null: false
    t.string "full_name"
    t.string "cnic"
    t.string "passport_number"
    t.string "campaign_name"
    t.bigint "created_by_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["campaign_name"], name: "index_sms_contacts_on_campaign_name"
    t.index ["created_by_id"], name: "index_sms_contacts_on_created_by_id"
    t.index ["mobile_number"], name: "index_sms_contacts_on_mobile_number", unique: true
    t.index ["public_id"], name: "index_sms_contacts_on_public_id", unique: true
  end

  create_table "sms_templates", force: :cascade do |t|
    t.string "message_code", null: false
    t.string "template_id_en"
    t.string "template_id_ur"
    t.boolean "enabled", default: true, null: false
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "custom", default: false, null: false
    t.string "name_en"
    t.string "name_ur"
    t.string "workflow_stage_code"
    t.string "custom_variables", default: [], null: false, array: true
    t.index ["message_code"], name: "index_sms_templates_on_message_code", unique: true
    t.index ["updated_by_id"], name: "index_sms_templates_on_updated_by_id"
    t.check_constraint "NOT custom OR name_en IS NOT NULL", name: "sms_templates_custom_named"
    t.check_constraint "custom OR (message_code::text = ANY (ARRAY['otp'::character varying::text, 'registered'::character varying::text, 'document_rejected'::character varying::text, 'medical_appointment'::character varying::text, 'fee_pending'::character varying::text, 'medical_unfit'::character varying::text, 'qvc_appointment'::character varying::text, 'visa_issued'::character varying::text, 'visa_rejected'::character varying::text, 'protection_call'::character varying::text, 'ticket_handover'::character varying::text, 'flight_details'::character varying::text, 'documents_submitted'::character varying::text, 'ticket_and_flight_details'::character varying::text, 'medical_appointment_changed'::character varying::text, 'qvc_appointment_changed'::character varying::text, 'flight_details_changed'::character varying::text]))", name: "sms_templates_message_code_known"
    t.check_constraint "message_code::text <> 'otp'::text OR enabled", name: "sms_templates_otp_always_enabled"
    t.check_constraint "message_code::text ~ '^[a-z0-9_]+$'::text", name: "sms_templates_message_code_format"
  end

  create_table "support_settings", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "phone_number"
    t.boolean "singleton_guard", default: true, null: false
    t.datetime "updated_at", null: false
    t.bigint "updated_by_id"
    t.index ["singleton_guard"], name: "index_support_settings_on_singleton_guard", unique: true
    t.index ["updated_by_id"], name: "index_support_settings_on_updated_by_id"
  end

  create_table "system_database_backups", force: :cascade do |t|
    t.bigint "byte_size"
    t.string "checksum_sha256"
    t.datetime "created_at", null: false
    t.integer "duration_seconds"
    t.text "error_message"
    t.string "public_id", null: false
    t.string "status_code", null: false
    t.datetime "taken_at", null: false
    t.datetime "updated_at", null: false
    t.index ["public_id"], name: "index_system_database_backups_on_public_id", unique: true
    t.index ["taken_at"], name: "index_system_database_backups_on_taken_at"
    t.check_constraint "public_id::text ~ '^[0-9a-f-]{36}$'::text", name: "system_database_backups_public_id_format"
    t.check_constraint "status_code::text = ANY (ARRAY['in_progress'::character varying::text, 'succeeded'::character varying::text, 'failed'::character varying::text])", name: "system_database_backups_status_code_allowed"
  end

  create_table "training_videos", force: :cascade do |t|
    t.string "title_en", null: false
    t.string "title_ur", null: false
    t.text "description_en"
    t.text "description_ur"
    t.integer "position", default: 0, null: false
    t.boolean "published", default: false, null: false
    t.bigint "created_by_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_training_videos_on_created_by_id"
    t.index ["published", "position", "id"], name: "index_training_videos_on_published_and_position_and_id"
    t.check_constraint "\"position\" >= 0", name: "training_videos_position_nonnegative"
  end

  create_table "user_campaign_scopes", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "campaign_id", null: false
    t.bigint "granted_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["campaign_id"], name: "index_user_campaign_scopes_on_campaign_id"
    t.index ["granted_by_id"], name: "index_user_campaign_scopes_on_granted_by_id"
    t.index ["user_id", "campaign_id"], name: "index_user_campaign_scopes_on_user_id_and_campaign_id", unique: true
  end

  create_table "user_country_scopes", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "country_id", null: false
    t.bigint "granted_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["country_id"], name: "index_user_country_scopes_on_country_id"
    t.index ["granted_by_id"], name: "index_user_country_scopes_on_granted_by_id"
    t.index ["user_id", "country_id"], name: "index_user_country_scopes_on_user_id_and_country_id", unique: true
  end

  create_table "user_module_levels", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "access_module_id", null: false
    t.string "level", null: false
    t.bigint "granted_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["access_module_id"], name: "index_user_module_levels_on_access_module_id"
    t.index ["granted_by_id"], name: "index_user_module_levels_on_granted_by_id"
    t.index ["user_id", "access_module_id"], name: "index_user_module_levels_on_user_id_and_access_module_id", unique: true
    t.check_constraint "level::text = 'none'::text OR (level::text = ANY (ARRAY['read'::character varying::text, 'write'::character varying::text, 'delete'::character varying::text, 'manage'::character varying::text]))", name: "user_module_levels_level"
  end

  create_table "users", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.integer "failed_attempts", default: 0, null: false
    t.datetime "invitation_accepted_at"
    t.datetime "invitation_expires_at"
    t.datetime "invitation_sent_at"
    t.string "invitation_token_digest"
    t.bigint "invited_by_id"
    t.datetime "locked_at"
    t.string "public_id", null: false
    t.datetime "remember_created_at"
    t.datetime "reset_password_sent_at"
    t.string "reset_password_token"
    t.string "role", default: "executive", null: false
    t.string "staff_state", default: "active", null: false
    t.string "unlock_token"
    t.datetime "updated_at", null: false
    t.bigint "selected_campaign_id"
    t.string "name", limit: 100
    t.string "scope_kind"
    t.index "lower((email)::text)", name: "index_users_on_lower_email", unique: true
    t.index ["invitation_token_digest"], name: "index_users_on_invitation_token_digest", unique: true
    t.index ["invited_by_id"], name: "index_users_on_invited_by_id"
    t.index ["public_id"], name: "index_users_on_public_id", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["role"], name: "index_users_on_role"
    t.index ["selected_campaign_id"], name: "index_users_on_selected_campaign_id"
    t.index ["staff_state"], name: "index_users_on_staff_state"
    t.index ["unlock_token"], name: "index_users_on_unlock_token", unique: true
    t.check_constraint "scope_kind IS NULL OR (scope_kind::text = ANY (ARRAY['all'::character varying::text, 'countries'::character varying::text, 'campaigns'::character varying::text]))", name: "users_scope_kind"
    t.check_constraint "staff_state::text = 'active'::text AND active = true OR (staff_state::text = ANY (ARRAY['invited'::character varying::text, 'suspended'::character varying::text])) AND active = false", name: "users_staff_state_matches_active"
    t.check_constraint "staff_state::text = ANY (ARRAY['invited'::character varying::text, 'active'::character varying::text, 'suspended'::character varying::text])", name: "users_staff_state"
  end

  create_table "workflow_stage_call_scripts", force: :cascade do |t|
    t.boolean "active", default: false, null: false
    t.text "announcement_en"
    t.text "announcement_ur"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "updated_by_id"
    t.string "workflow_stage_code", null: false
    t.string "voice_id"
    t.string "title_en"
    t.string "title_ur"
    t.index ["updated_by_id"], name: "index_workflow_stage_call_scripts_on_updated_by_id"
    t.index ["workflow_stage_code"], name: "index_workflow_stage_call_scripts_on_workflow_stage_code", unique: true
    t.check_constraint "workflow_stage_code::text ~ '^[a-z0-9_]+$'::text", name: "workflow_stage_call_scripts_stage_code_format"
  end

  create_table "workflow_stages", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.string "code", null: false
    t.datetime "created_at", null: false
    t.integer "position", null: false
    t.boolean "system_defined", default: true, null: false
    t.datetime "updated_at", null: false
    t.string "name_en", limit: 120
    t.string "name_ur", limit: 120
    t.index ["code"], name: "index_workflow_stages_on_code", unique: true
    t.index ["position"], name: "index_workflow_stages_on_position", unique: true
    t.check_constraint "code::text ~ '^[a-z0-9_]+$'::text", name: "workflow_stages_code_format"
  end

  add_foreign_key "access_control_settings", "users", column: "updated_by_id"
  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "ai_call_operational_settings", "users", column: "updated_by_id"
  add_foreign_key "app_announcements", "campaigns", on_delete: :nullify
  add_foreign_key "app_announcements", "candidates"
  add_foreign_key "app_announcements", "users", column: "created_by_id"
  add_foreign_key "app_feature_settings", "users", column: "updated_by_id"
  add_foreign_key "audit_events", "candidate_assignments"
  add_foreign_key "audit_events", "candidates"
  add_foreign_key "audit_events", "users", column: "actor_id"
  add_foreign_key "authentication_events", "sessions"
  add_foreign_key "authentication_events", "users"
  add_foreign_key "bulk_call_batch_items", "bulk_call_batches"
  add_foreign_key "bulk_call_batch_items", "candidate_ai_calls"
  add_foreign_key "bulk_call_batch_items", "candidate_assignments"
  add_foreign_key "bulk_call_batch_items", "candidates"
  add_foreign_key "bulk_call_batches", "robocall_voices"
  add_foreign_key "bulk_call_batches", "users", column: "created_by_id"
  add_foreign_key "bulk_sms_batches", "users", column: "created_by_id"
  add_foreign_key "bulk_stage_update_items", "bulk_stage_updates"
  add_foreign_key "bulk_stage_update_items", "candidate_assignments"
  add_foreign_key "bulk_stage_update_items", "candidates"
  add_foreign_key "bulk_stage_updates", "campaigns", on_delete: :nullify
  add_foreign_key "bulk_stage_updates", "users", column: "created_by_id"
  add_foreign_key "campaigns", "countries"
  add_foreign_key "campaigns", "users", column: "created_by_id"
  add_foreign_key "candidate_ai_call_events", "candidate_ai_calls"
  add_foreign_key "candidate_ai_call_events", "users", column: "actor_id"
  add_foreign_key "candidate_ai_call_transcripts", "candidate_ai_calls"
  add_foreign_key "candidate_ai_calls", "candidate_assignments"
  add_foreign_key "candidate_ai_calls", "candidates"
  add_foreign_key "candidate_ai_calls", "communications"
  add_foreign_key "candidate_ai_calls", "users", column: "reviewed_by_id"
  add_foreign_key "candidate_ai_calls", "users", column: "triggered_by_id"
  add_foreign_key "candidate_assignments", "campaigns"
  add_foreign_key "candidate_assignments", "candidates"
  add_foreign_key "candidate_assignments", "countries"
  add_foreign_key "candidate_assignments", "crafts"
  add_foreign_key "candidate_assignments", "mobilization_process_stages", column: "current_mobilization_process_stage_id"
  add_foreign_key "candidate_assignments", "mobilization_processes"
  add_foreign_key "candidate_assignments", "projects"
  add_foreign_key "candidate_assignments", "users", column: "created_by_id"
  add_foreign_key "candidate_assignments", "workflow_stages", column: "current_workflow_stage_id"
  add_foreign_key "candidate_bank_details", "candidate_assignments"
  add_foreign_key "candidate_bank_details", "users", column: "checked_by_id"
  add_foreign_key "candidate_bank_details", "users", column: "reviewed_by_id"
  add_foreign_key "candidate_consents", "candidates"
  add_foreign_key "candidate_document_downloads", "campaigns", on_delete: :nullify
  add_foreign_key "candidate_document_downloads", "users", column: "requested_by_id"
  add_foreign_key "candidate_document_files", "candidate_documents"
  add_foreign_key "candidate_document_submission_items", "candidate_document_submissions"
  add_foreign_key "candidate_document_submission_items", "candidate_documents"
  add_foreign_key "candidate_document_submissions", "candidate_assignments"
  add_foreign_key "candidate_documents", "candidate_assignments"
  add_foreign_key "candidate_documents", "document_types"
  add_foreign_key "candidate_documents", "users", column: "checked_by_id"
  add_foreign_key "candidate_documents", "users", column: "uploaded_by_id"
  add_foreign_key "candidate_documents", "users", column: "verified_by_id"
  add_foreign_key "candidate_flight_details", "candidate_assignments"
  add_foreign_key "candidate_flight_details", "candidate_stage_histories"
  add_foreign_key "candidate_flight_details", "candidate_stage_histories", column: "mobilized_stage_history_id"
  add_foreign_key "candidate_flight_details", "users", column: "boarding_pass_rejected_by_id"
  add_foreign_key "candidate_flight_details", "users", column: "mobilized_recorded_by_id"
  add_foreign_key "candidate_flight_details", "users", column: "recorded_by_id"
  add_foreign_key "candidate_import_batches", "campaigns"
  add_foreign_key "candidate_import_batches", "users", column: "actor_id"
  add_foreign_key "candidate_import_row_results", "candidate_import_batches"
  add_foreign_key "candidate_medical_results", "candidate_assignments"
  add_foreign_key "candidate_medical_results", "candidate_stage_histories"
  add_foreign_key "candidate_medical_results", "users", column: "recorded_by_id"
  add_foreign_key "candidate_notification_settings", "users", column: "updated_by_id"
  add_foreign_key "candidate_notifications", "app_announcements", on_delete: :nullify
  add_foreign_key "candidate_notifications", "candidate_assignments"
  add_foreign_key "candidate_notifications", "candidates"
  add_foreign_key "candidate_otp_challenges", "candidates"
  add_foreign_key "candidate_otp_challenges", "users", column: "sent_by_id"
  add_foreign_key "candidate_protection_records", "candidate_assignments"
  add_foreign_key "candidate_protection_records", "users", column: "appeared_recorded_by_id"
  add_foreign_key "candidate_protection_records", "users", column: "ready_recorded_by_id"
  add_foreign_key "candidate_push_devices", "candidate_sessions", on_delete: :cascade
  add_foreign_key "candidate_qvc_attempts", "candidate_assignments"
  add_foreign_key "candidate_qvc_attempts", "users", column: "outcome_recorded_by_id"
  add_foreign_key "candidate_qvc_attempts", "users", column: "scheduled_by_id"
  add_foreign_key "candidate_refresh_tokens", "candidate_refresh_tokens", column: "replaced_by_id", on_delete: :nullify
  add_foreign_key "candidate_refresh_tokens", "candidate_sessions"
  add_foreign_key "candidate_sessions", "candidates"
  add_foreign_key "candidate_sms_deliveries", "bulk_sms_batches"
  add_foreign_key "candidate_sms_deliveries", "candidate_assignments"
  add_foreign_key "candidate_sms_deliveries", "candidates"
  add_foreign_key "candidate_sms_deliveries", "users", column: "sent_by_id"
  add_foreign_key "candidate_stage_histories", "candidate_assignments"
  add_foreign_key "candidate_stage_histories", "mobilization_process_stages", column: "from_mobilization_process_stage_id"
  add_foreign_key "candidate_stage_histories", "mobilization_process_stages", column: "to_mobilization_process_stage_id"
  add_foreign_key "candidate_stage_histories", "mobilization_processes"
  add_foreign_key "candidate_stage_histories", "users", column: "actor_id"
  add_foreign_key "candidate_stage_histories", "workflow_stages", column: "from_workflow_stage_id"
  add_foreign_key "candidate_stage_histories", "workflow_stages", column: "to_workflow_stage_id"
  add_foreign_key "candidate_stage_history_corrections", "candidate_stage_histories"
  add_foreign_key "candidate_stage_history_corrections", "users", column: "updated_by_id"
  add_foreign_key "candidate_visa_decisions", "candidate_assignments"
  add_foreign_key "candidate_visa_decisions", "candidate_stage_histories"
  add_foreign_key "candidate_visa_decisions", "users", column: "recorded_by_id"
  add_foreign_key "candidate_workflow_events", "candidate_assignments"
  add_foreign_key "candidate_workflow_events", "candidate_stage_histories"
  add_foreign_key "candidate_workflow_events", "candidates"
  add_foreign_key "candidate_workflow_events", "users", column: "actor_id"
  add_foreign_key "candidates", "users", column: "created_by_id"
  add_foreign_key "candidates", "users", column: "profile_photo_reviewed_by_id"
  add_foreign_key "communications", "candidate_assignments"
  add_foreign_key "communications", "users", column: "initiated_by_id"
  add_foreign_key "document_approval_batch_items", "candidate_assignments"
  add_foreign_key "document_approval_batch_items", "candidates"
  add_foreign_key "document_approval_batch_items", "document_approval_batches"
  add_foreign_key "document_approval_batches", "campaigns", on_delete: :nullify
  add_foreign_key "document_approval_batches", "users", column: "created_by_id"
  add_foreign_key "document_extractions", "candidate_documents"
  add_foreign_key "document_requirements", "countries"
  add_foreign_key "document_requirements", "crafts"
  add_foreign_key "document_requirements", "document_types"
  add_foreign_key "document_requirements", "projects"
  add_foreign_key "flight_detail_settings", "users", column: "updated_by_id"
  add_foreign_key "medical_appointment_settings", "users", column: "updated_by_id"
  add_foreign_key "mobilization_process_stages", "mobilization_processes"
  add_foreign_key "mobilization_process_stages", "workflow_stages"
  add_foreign_key "mobilization_processes", "countries"
  add_foreign_key "mobilization_processes", "users", column: "created_by_id"
  add_foreign_key "mobilization_processes", "users", column: "published_by_id"
  add_foreign_key "onboarding_fee_settings", "users", column: "updated_by_id"
  add_foreign_key "payment_events", "candidate_assignments"
  add_foreign_key "payment_events", "payments"
  add_foreign_key "payment_events", "users", column: "actor_id"
  add_foreign_key "payment_reconciliation_findings", "payment_reconciliation_runs"
  add_foreign_key "payment_reconciliation_findings", "payments"
  add_foreign_key "payment_reconciliation_findings", "users", column: "resolved_by_id"
  add_foreign_key "payment_reconciliation_runs", "users", column: "initiated_by_id"
  add_foreign_key "payments", "candidate_assignments"
  add_foreign_key "payments", "users", column: "recorded_by_id"
  add_foreign_key "push_permission_prompt_settings", "users", column: "updated_by_id"
  add_foreign_key "qvc_appointment_settings", "users", column: "updated_by_id"
  add_foreign_key "refresh_tokens", "refresh_tokens", column: "replaced_by_id"
  add_foreign_key "refresh_tokens", "sessions"
  add_foreign_key "robocall_voices", "users", column: "created_by_id"
  add_foreign_key "robocall_voices", "users", column: "updated_by_id"
  add_foreign_key "role_module_levels", "access_modules"
  add_foreign_key "role_module_levels", "roles"
  add_foreign_key "role_permissions", "permissions", on_delete: :cascade
  add_foreign_key "role_permissions", "roles", on_delete: :cascade
  add_foreign_key "sessions", "users"
  add_foreign_key "sms_contact_deliveries", "bulk_sms_batches"
  add_foreign_key "sms_contact_deliveries", "sms_contacts"
  add_foreign_key "sms_contact_deliveries", "users", column: "sent_by_id"
  add_foreign_key "sms_contact_group_memberships", "sms_contact_groups"
  add_foreign_key "sms_contact_group_memberships", "sms_contacts"
  add_foreign_key "sms_contact_groups", "users", column: "created_by_id"
  add_foreign_key "sms_contact_import_rows", "sms_contact_imports"
  add_foreign_key "sms_contact_import_rows", "sms_contacts"
  add_foreign_key "sms_contact_imports", "sms_contact_groups", on_delete: :nullify
  add_foreign_key "sms_contact_imports", "users", column: "created_by_id"
  add_foreign_key "sms_contacts", "users", column: "created_by_id"
  add_foreign_key "sms_templates", "users", column: "updated_by_id"
  add_foreign_key "support_settings", "users", column: "updated_by_id"
  add_foreign_key "training_videos", "users", column: "created_by_id"
  add_foreign_key "user_campaign_scopes", "campaigns"
  add_foreign_key "user_campaign_scopes", "users"
  add_foreign_key "user_campaign_scopes", "users", column: "granted_by_id"
  add_foreign_key "user_country_scopes", "countries"
  add_foreign_key "user_country_scopes", "users"
  add_foreign_key "user_country_scopes", "users", column: "granted_by_id"
  add_foreign_key "user_module_levels", "access_modules"
  add_foreign_key "user_module_levels", "users"
  add_foreign_key "user_module_levels", "users", column: "granted_by_id"
  add_foreign_key "users", "campaigns", column: "selected_campaign_id", on_delete: :nullify
  add_foreign_key "users", "roles", column: "role", primary_key: "code"
  add_foreign_key "users", "users", column: "invited_by_id"
  add_foreign_key "workflow_stage_call_scripts", "users", column: "updated_by_id"
end
