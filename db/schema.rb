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

ActiveRecord::Schema[7.2].define(version: 2026_12_24_120000) do
  # These extensions should be enabled to support this database
  enable_extension "pg_stat_statements"
  enable_extension "pg_trgm"
  enable_extension "pgcrypto"
  enable_extension "plpgsql"
  enable_extension "vector"

  create_table "access_tokens", force: :cascade do |t|
    t.string "owner_type"
    t.bigint "owner_id"
    t.string "token"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["owner_type", "owner_id"], name: "index_access_tokens_on_owner_type_and_owner_id"
    t.index ["token"], name: "index_access_tokens_on_token", unique: true
  end

  create_table "account_saml_settings", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "sso_url"
    t.text "certificate"
    t.string "sp_entity_id"
    t.string "idp_entity_id"
    t.json "role_mappings", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_account_saml_settings_on_account_id"
  end

  create_table "account_users", force: :cascade do |t|
    t.bigint "account_id"
    t.bigint "user_id"
    t.integer "role", default: 0
    t.bigint "inviter_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "active_at", precision: nil
    t.integer "availability", default: 0, null: false
    t.boolean "auto_offline", default: true, null: false
    t.bigint "custom_role_id"
    t.bigint "agent_capacity_policy_id"
    t.index ["account_id", "user_id"], name: "uniq_user_id_per_account_id", unique: true
    t.index ["account_id"], name: "index_account_users_on_account_id"
    t.index ["agent_capacity_policy_id"], name: "index_account_users_on_agent_capacity_policy_id"
    t.index ["custom_role_id"], name: "index_account_users_on_custom_role_id"
    t.index ["user_id"], name: "index_account_users_on_user_id"
  end

  create_table "accounts", id: :serial, force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "locale", default: 0
    t.string "domain", limit: 100
    t.string "support_email", limit: 100
    t.bigint "feature_flags", default: 0, null: false
    t.integer "auto_resolve_duration"
    t.jsonb "limits", default: {}
    t.jsonb "custom_attributes", default: {}
    t.integer "status", default: 0
    t.jsonb "internal_attributes", default: {}, null: false
    t.jsonb "settings", default: {}
    t.bigint "feature_flags_ext_1", default: 0, null: false
    t.index ["status"], name: "index_accounts_on_status"
  end

  create_table "action_mailbox_inbound_emails", force: :cascade do |t|
    t.integer "status", default: 0, null: false
    t.string "message_id", null: false
    t.string "message_checksum", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["message_id", "message_checksum"], name: "index_action_mailbox_inbound_emails_uniqueness", unique: true
  end

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", precision: nil, null: false
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "agent_bot_inboxes", force: :cascade do |t|
    t.integer "inbox_id"
    t.integer "agent_bot_id"
    t.integer "status", default: 0
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "account_id"
  end

  create_table "agent_bots", force: :cascade do |t|
    t.string "name"
    t.string "description"
    t.string "outgoing_url"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "account_id"
    t.integer "bot_type", default: 0
    t.jsonb "bot_config", default: {}
    t.string "secret"
    t.index ["account_id"], name: "index_agent_bots_on_account_id"
  end

  create_table "agent_capacity_policies", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", limit: 255, null: false
    t.text "description"
    t.jsonb "exclusion_rules", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_agent_capacity_policies_on_account_id"
  end

  create_table "agent_sessions", force: :cascade do |t|
    t.integer "session_type", null: false
    t.string "subject_type", null: false
    t.bigint "subject_id", null: false
    t.string "result_type"
    t.bigint "result_id"
    t.bigint "account_id", null: false
    t.bigint "assistant_id", null: false
    t.bigint "user_id"
    t.string "llm_model"
    t.float "credits_consumed"
    t.jsonb "faq_ids", default: []
    t.jsonb "document_ids", default: []
    t.jsonb "scenario_ids", default: []
    t.jsonb "run_context", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "cited_document_ids", default: [], null: false
    t.jsonb "used_faq_ids", default: [], null: false
    t.index ["account_id", "result_type", "result_id"], name: "idx_on_account_id_result_type_result_id_ca66c00cd7"
    t.index ["account_id", "session_type", "created_at"], name: "idx_on_account_id_session_type_created_at_c20a14bd4e"
    t.index ["account_id", "subject_type", "subject_id"], name: "idx_on_account_id_subject_type_subject_id_6d60963b3d"
    t.index ["account_id"], name: "index_agent_sessions_on_account_id"
    t.index ["assistant_id"], name: "index_agent_sessions_on_assistant_id"
    t.index ["cited_document_ids"], name: "index_agent_sessions_on_cited_document_ids", using: :gin
    t.index ["document_ids"], name: "index_agent_sessions_on_document_ids", using: :gin
    t.index ["used_faq_ids"], name: "index_agent_sessions_on_used_faq_ids", using: :gin
    t.index ["user_id"], name: "index_agent_sessions_on_user_id"
  end

  create_table "applied_slas", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "sla_policy_id", null: false
    t.bigint "conversation_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "sla_status", default: 0
    t.datetime "completed_at"
    t.index ["account_id", "sla_policy_id", "conversation_id"], name: "index_applied_slas_on_account_sla_policy_conversation", unique: true
    t.index ["account_id"], name: "index_applied_slas_on_account_id"
    t.index ["conversation_id"], name: "index_applied_slas_on_conversation_id"
    t.index ["sla_policy_id"], name: "index_applied_slas_on_sla_policy_id"
  end

  create_table "article_embeddings", force: :cascade do |t|
    t.bigint "article_id", null: false
    t.text "term", null: false
    t.vector "embedding", limit: 1536
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["embedding"], name: "index_article_embeddings_on_embedding", using: :ivfflat
  end

  create_table "articles", force: :cascade do |t|
    t.integer "account_id", null: false
    t.integer "portal_id", null: false
    t.integer "category_id"
    t.integer "folder_id"
    t.string "title"
    t.text "description"
    t.text "content"
    t.integer "status"
    t.integer "views"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "author_id"
    t.bigint "associated_article_id"
    t.jsonb "meta", default: {}
    t.string "slug", null: false
    t.integer "position"
    t.string "locale", default: "en", null: false
    t.string "draft_title"
    t.text "draft_content"
    t.index ["account_id"], name: "index_articles_on_account_id"
    t.index ["associated_article_id"], name: "index_articles_on_associated_article_id"
    t.index ["author_id"], name: "index_articles_on_author_id"
    t.index ["portal_id"], name: "index_articles_on_portal_id"
    t.index ["slug"], name: "index_articles_on_slug", unique: true
    t.index ["status"], name: "index_articles_on_status"
    t.index ["views"], name: "index_articles_on_views"
  end

  create_table "assignment_policies", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", limit: 255, null: false
    t.text "description"
    t.integer "assignment_order", default: 0, null: false
    t.integer "conversation_priority", default: 0, null: false
    t.integer "fair_distribution_limit", default: 100, null: false
    t.integer "fair_distribution_window", default: 3600, null: false
    t.boolean "enabled", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "exclude_older_than_hours", default: 168
    t.index ["account_id", "name"], name: "index_assignment_policies_on_account_id_and_name", unique: true
    t.index ["account_id"], name: "index_assignment_policies_on_account_id"
    t.index ["enabled"], name: "index_assignment_policies_on_enabled"
  end

  create_table "attachments", id: :serial, force: :cascade do |t|
    t.integer "file_type", default: 0
    t.string "external_url"
    t.float "coordinates_lat", default: 0.0
    t.float "coordinates_long", default: 0.0
    t.integer "message_id", null: false
    t.integer "account_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "fallback_title"
    t.string "extension"
    t.jsonb "meta", default: {}
    t.index ["account_id"], name: "index_attachments_on_account_id"
    t.index ["message_id"], name: "index_attachments_on_message_id"
  end

  create_table "audits", force: :cascade do |t|
    t.bigint "auditable_id"
    t.string "auditable_type"
    t.bigint "associated_id"
    t.string "associated_type"
    t.bigint "user_id"
    t.string "user_type"
    t.string "username"
    t.string "action"
    t.jsonb "audited_changes"
    t.integer "version", default: 0
    t.string "comment"
    t.string "remote_address"
    t.string "request_uuid"
    t.datetime "created_at", precision: nil
    t.string "city"
    t.string "country"
    t.string "country_code"
    t.index ["associated_type", "associated_id", "created_at"], name: "index_audits_on_associated_and_created_at"
    t.index ["associated_type", "associated_id"], name: "associated_index"
    t.index ["auditable_type", "auditable_id", "version"], name: "auditable_index"
    t.index ["created_at"], name: "index_audits_on_created_at"
    t.index ["request_uuid"], name: "index_audits_on_request_uuid"
    t.index ["user_id", "user_type"], name: "user_index"
  end

  create_table "automation_rule_pending_executions", force: :cascade do |t|
    t.bigint "automation_rule_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "account_id", null: false
    t.bigint "message_id"
    t.datetime "due_at", null: false
    t.string "episode_key", null: false
    t.integer "status", default: 0, null: false
    t.string "skip_reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_automation_rule_pending_executions_on_account_id"
    t.index ["automation_rule_id", "conversation_id", "episode_key"], name: "uniq_automation_pending_execution_episode", unique: true
    t.index ["automation_rule_id"], name: "index_automation_rule_pending_executions_on_automation_rule_id"
    t.index ["conversation_id"], name: "index_automation_rule_pending_executions_on_conversation_id"
    t.index ["status", "due_at"], name: "index_automation_rule_pending_executions_on_status_and_due_at"
    t.index ["status", "updated_at"], name: "index_automation_pending_executions_on_status_and_updated_at"
  end

  create_table "automation_rules", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.text "description"
    t.string "event_name", null: false
    t.jsonb "conditions", default: "{}", null: false
    t.jsonb "actions", default: "{}", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "active", default: true, null: false
    t.integer "execution_delay"
    t.index ["account_id"], name: "index_automation_rules_on_account_id"
  end

  create_table "calls", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "inbox_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "message_id"
    t.bigint "accepted_by_agent_id"
    t.string "provider_call_id", null: false
    t.integer "provider", default: 0, null: false
    t.integer "direction", null: false
    t.string "status", default: "ringing", null: false
    t.datetime "started_at"
    t.integer "duration_seconds"
    t.string "end_reason"
    t.jsonb "meta", default: {}
    t.text "transcript"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "contact_id"], name: "index_calls_on_account_id_and_contact_id"
    t.index ["account_id", "conversation_id"], name: "index_calls_on_account_id_and_conversation_id"
    t.index ["account_id", "created_at"], name: "index_calls_on_account_id_and_created_at"
    t.index ["message_id"], name: "index_calls_on_message_id"
    t.index ["provider", "provider_call_id"], name: "index_calls_on_provider_and_provider_call_id", unique: true
  end

  create_table "campaign_recipients", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "campaign_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "inbox_id", null: false
    t.string "source_id"
    t.integer "status", default: 0, null: false
    t.string "error_code"
    t.string "error_title"
    t.text "error_message"
    t.text "message_content"
    t.datetime "sent_at"
    t.datetime "delivered_at"
    t.datetime "read_at"
    t.datetime "failed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "campaign_id"], name: "index_campaign_recipients_on_account_id_and_campaign_id"
    t.index ["account_id"], name: "index_campaign_recipients_on_account_id"
    t.index ["campaign_id", "contact_id"], name: "index_campaign_recipients_on_campaign_id_and_contact_id", unique: true
    t.index ["campaign_id", "status"], name: "index_campaign_recipients_on_campaign_id_and_status"
    t.index ["campaign_id"], name: "index_campaign_recipients_on_campaign_id"
    t.index ["contact_id"], name: "index_campaign_recipients_on_contact_id"
    t.index ["inbox_id"], name: "index_campaign_recipients_on_inbox_id"
    t.index ["source_id"], name: "index_campaign_recipients_on_source_id", unique: true, where: "(source_id IS NOT NULL)"
  end

  create_table "campaigns", force: :cascade do |t|
    t.integer "display_id", null: false
    t.string "title", null: false
    t.text "description"
    t.text "message", null: false
    t.integer "sender_id"
    t.boolean "enabled", default: true
    t.bigint "account_id", null: false
    t.bigint "inbox_id", null: false
    t.jsonb "trigger_rules", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "campaign_type", default: 0, null: false
    t.integer "campaign_status", default: 0, null: false
    t.jsonb "audience", default: []
    t.datetime "scheduled_at", precision: nil
    t.boolean "trigger_only_during_business_hours", default: false
    t.jsonb "template_params"
    t.datetime "started_at"
    t.datetime "completed_at"
    t.index ["account_id"], name: "index_campaigns_on_account_id"
    t.index ["campaign_status"], name: "index_campaigns_on_campaign_status"
    t.index ["campaign_type"], name: "index_campaigns_on_campaign_type"
    t.index ["inbox_id"], name: "index_campaigns_on_inbox_id"
    t.index ["scheduled_at"], name: "index_campaigns_on_scheduled_at"
  end

  create_table "canned_responses", id: :serial, force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "short_code"
    t.text "content"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
  end

  create_table "captain_assistant_responses", force: :cascade do |t|
    t.string "question", null: false
    t.text "answer", null: false
    t.vector "embedding", limit: 1536
    t.bigint "assistant_id", null: false
    t.bigint "documentable_id"
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "status", default: 1, null: false
    t.string "documentable_type"
    t.boolean "edited", default: false, null: false
    t.index ["account_id"], name: "index_captain_assistant_responses_on_account_id"
    t.index ["assistant_id"], name: "index_captain_assistant_responses_on_assistant_id"
    t.index ["documentable_id", "documentable_type"], name: "idx_cap_asst_resp_on_documentable"
    t.index ["embedding"], name: "vector_idx_knowledge_entries_embedding", using: :ivfflat
    t.index ["status"], name: "index_captain_assistant_responses_on_status"
  end

  create_table "captain_assistants", force: :cascade do |t|
    t.string "name", null: false
    t.bigint "account_id", null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "config", default: {}, null: false
    t.jsonb "response_guidelines", default: []
    t.jsonb "guardrails", default: []
    t.index ["account_id"], name: "index_captain_assistants_on_account_id"
  end

  create_table "captain_custom_tools", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "slug", null: false
    t.string "title", null: false
    t.text "description"
    t.string "http_method", default: "GET", null: false
    t.text "endpoint_url", null: false
    t.text "request_template"
    t.text "response_template"
    t.string "auth_type", default: "none"
    t.jsonb "auth_config", default: {}
    t.jsonb "param_schema", default: []
    t.boolean "enabled", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "slug"], name: "index_captain_custom_tools_on_account_id_and_slug", unique: true
    t.index ["account_id"], name: "index_captain_custom_tools_on_account_id"
  end

  create_table "captain_documents", force: :cascade do |t|
    t.string "name"
    t.text "external_link", null: false
    t.text "content"
    t.bigint "assistant_id", null: false
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "status", default: 0, null: false
    t.jsonb "metadata", default: {}
    t.integer "sync_status"
    t.datetime "last_synced_at"
    t.datetime "last_sync_attempted_at"
    t.index "assistant_id, md5(external_link)", name: "idx_captain_documents_on_assistant_id_and_external_link_md5", unique: true
    t.index ["account_id", "assistant_id", "sync_status", "last_synced_at"], name: "idx_captain_documents_on_account_assistant_sync_stats"
    t.index ["account_id", "sync_status"], name: "index_captain_documents_on_account_id_and_sync_status"
    t.index ["account_id"], name: "index_captain_documents_on_account_id"
    t.index ["assistant_id"], name: "index_captain_documents_on_assistant_id"
    t.index ["status"], name: "index_captain_documents_on_status"
  end

  create_table "captain_faq_observations", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "faq_suggestion_id"
    t.string "generated_question", null: false
    t.text "generated_answer", null: false
    t.string "language", default: "en", null: false
    t.integer "status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_captain_faq_observations_on_account_id"
    t.index ["conversation_id", "faq_suggestion_id"], name: "idx_captain_faq_observations_on_conversation_and_suggestion", unique: true, where: "(faq_suggestion_id IS NOT NULL)"
    t.index ["conversation_id"], name: "index_captain_faq_observations_on_conversation_id"
    t.index ["faq_suggestion_id"], name: "index_captain_faq_observations_on_faq_suggestion_id"
  end

  create_table "captain_faq_suggestions", force: :cascade do |t|
    t.string "question", null: false
    t.text "answer", null: false
    t.vector "embedding", limit: 1536
    t.bigint "assistant_id", null: false
    t.bigint "account_id", null: false
    t.string "language", default: "en", null: false
    t.integer "source_count", default: 0, null: false
    t.integer "status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "assistant_id", "status", "language"], name: "idx_cap_faq_suggestions_on_account_assistant_status_language"
    t.index ["account_id"], name: "index_captain_faq_suggestions_on_account_id"
    t.index ["assistant_id"], name: "index_captain_faq_suggestions_on_assistant_id"
    t.index ["embedding"], name: "vector_idx_captain_faq_suggestions_embedding", opclass: :vector_cosine_ops, using: :ivfflat
  end

  create_table "captain_inboxes", force: :cascade do |t|
    t.bigint "captain_assistant_id", null: false
    t.bigint "inbox_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["captain_assistant_id", "inbox_id"], name: "index_captain_inboxes_on_captain_assistant_id_and_inbox_id", unique: true
    t.index ["captain_assistant_id"], name: "index_captain_inboxes_on_captain_assistant_id"
    t.index ["inbox_id"], name: "index_captain_inboxes_on_inbox_id"
  end

  create_table "captain_message_reports", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "message_id", null: false
    t.bigint "user_id", null: false
    t.string "report_reason", null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_captain_message_reports_on_account_id"
    t.index ["conversation_id"], name: "index_captain_message_reports_on_conversation_id"
    t.index ["message_id"], name: "index_captain_message_reports_on_message_id"
    t.index ["user_id"], name: "index_captain_message_reports_on_user_id"
  end

  create_table "captain_scenarios", force: :cascade do |t|
    t.string "title"
    t.text "description"
    t.text "instruction"
    t.jsonb "tools", default: []
    t.boolean "enabled", default: true, null: false
    t.bigint "assistant_id", null: false
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_captain_scenarios_on_account_id"
    t.index ["assistant_id", "enabled"], name: "index_captain_scenarios_on_assistant_id_and_enabled"
    t.index ["assistant_id"], name: "index_captain_scenarios_on_assistant_id"
    t.index ["enabled"], name: "index_captain_scenarios_on_enabled"
  end

  create_table "categories", force: :cascade do |t|
    t.integer "account_id", null: false
    t.integer "portal_id", null: false
    t.string "name"
    t.text "description"
    t.integer "position"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "locale", default: "en"
    t.string "slug", null: false
    t.bigint "parent_category_id"
    t.bigint "associated_category_id"
    t.string "icon", default: ""
    t.string "icon_color", default: ""
    t.index ["associated_category_id"], name: "index_categories_on_associated_category_id"
    t.index ["locale", "account_id"], name: "index_categories_on_locale_and_account_id"
    t.index ["locale"], name: "index_categories_on_locale"
    t.index ["parent_category_id"], name: "index_categories_on_parent_category_id"
    t.index ["slug", "locale", "portal_id"], name: "index_categories_on_slug_and_locale_and_portal_id", unique: true
  end

  create_table "channel_api", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "webhook_url"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "identifier"
    t.string "hmac_token"
    t.boolean "hmac_mandatory", default: false
    t.jsonb "additional_attributes", default: {}
    t.string "secret"
    t.index ["hmac_token"], name: "index_channel_api_on_hmac_token", unique: true
    t.index ["identifier"], name: "index_channel_api_on_identifier", unique: true
  end

  create_table "channel_email", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "email", null: false
    t.string "forward_to_email", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "imap_enabled", default: false
    t.string "imap_address", default: ""
    t.integer "imap_port", default: 0
    t.string "imap_login", default: ""
    t.string "imap_password", default: ""
    t.boolean "imap_enable_ssl", default: true
    t.boolean "smtp_enabled", default: false
    t.string "smtp_address", default: ""
    t.integer "smtp_port", default: 0
    t.string "smtp_login", default: ""
    t.string "smtp_password", default: ""
    t.string "smtp_domain", default: ""
    t.boolean "smtp_enable_starttls_auto", default: true
    t.string "smtp_authentication", default: "login"
    t.string "smtp_openssl_verify_mode", default: "none"
    t.boolean "smtp_enable_ssl_tls", default: false
    t.jsonb "provider_config", default: {}
    t.string "provider"
    t.string "imap_authentication", default: "plain"
    t.boolean "verified_for_sending", default: false, null: false
    t.index ["email"], name: "index_channel_email_on_email", unique: true
    t.index ["forward_to_email"], name: "index_channel_email_on_forward_to_email", unique: true
  end

  create_table "channel_facebook_pages", id: :serial, force: :cascade do |t|
    t.string "page_id", null: false
    t.string "user_access_token", null: false
    t.string "page_access_token", null: false
    t.integer "account_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "instagram_id"
    t.string "provider_name"
    t.index ["page_id", "account_id"], name: "index_channel_facebook_pages_on_page_id_and_account_id", unique: true
    t.index ["page_id"], name: "index_channel_facebook_pages_on_page_id"
  end

  create_table "channel_instagram", force: :cascade do |t|
    t.string "access_token", null: false
    t.datetime "expires_at", null: false
    t.integer "account_id", null: false
    t.string "instagram_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "provider_name"
    t.index ["instagram_id"], name: "index_channel_instagram_on_instagram_id", unique: true
  end

  create_table "channel_line", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "line_channel_id", null: false
    t.string "line_channel_secret", null: false
    t.string "line_channel_token", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["line_channel_id"], name: "index_channel_line_on_line_channel_id", unique: true
  end

  create_table "channel_sms", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "phone_number", null: false
    t.string "provider", default: "default"
    t.jsonb "provider_config", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["phone_number"], name: "index_channel_sms_on_phone_number", unique: true
  end

  create_table "channel_telegram", force: :cascade do |t|
    t.string "bot_name"
    t.integer "account_id", null: false
    t.string "bot_token", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["bot_token"], name: "index_channel_telegram_on_bot_token", unique: true
  end

  create_table "channel_tiktok", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "business_id", null: false
    t.string "access_token", null: false
    t.datetime "expires_at", null: false
    t.string "refresh_token", null: false
    t.datetime "refresh_token_expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "provider_name"
    t.index ["business_id"], name: "index_channel_tiktok_on_business_id", unique: true
  end

  create_table "channel_twilio_sms", force: :cascade do |t|
    t.string "phone_number"
    t.string "auth_token", null: false
    t.string "account_sid", null: false
    t.integer "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "medium", default: 0
    t.string "messaging_service_sid"
    t.string "api_key_sid"
    t.jsonb "content_templates", default: {}
    t.datetime "content_templates_last_updated"
    t.boolean "voice_enabled", default: false, null: false
    t.string "twiml_app_sid"
    t.string "api_key_secret"
    t.jsonb "provider_config", default: {}
    t.index ["account_sid", "phone_number"], name: "index_channel_twilio_sms_on_account_sid_and_phone_number", unique: true
    t.index ["messaging_service_sid"], name: "index_channel_twilio_sms_on_messaging_service_sid", unique: true
    t.index ["phone_number"], name: "index_channel_twilio_sms_on_phone_number", unique: true
  end

  create_table "channel_twitter_profiles", force: :cascade do |t|
    t.string "profile_id", null: false
    t.string "twitter_access_token", null: false
    t.string "twitter_access_token_secret", null: false
    t.integer "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "tweets_enabled", default: true
    t.index ["account_id", "profile_id"], name: "index_channel_twitter_profiles_on_account_id_and_profile_id", unique: true
  end

  create_table "channel_web_widgets", id: :serial, force: :cascade do |t|
    t.string "website_url"
    t.integer "account_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "website_token"
    t.string "widget_color", default: "#1f93ff"
    t.string "welcome_title"
    t.string "welcome_tagline"
    t.integer "feature_flags", default: 7, null: false
    t.integer "reply_time", default: 0
    t.string "hmac_token"
    t.boolean "pre_chat_form_enabled", default: false
    t.jsonb "pre_chat_form_options", default: {}
    t.boolean "hmac_mandatory", default: false
    t.boolean "continuity_via_email", default: true, null: false
    t.text "allowed_domains", default: ""
    t.index ["hmac_token"], name: "index_channel_web_widgets_on_hmac_token", unique: true
    t.index ["website_token"], name: "index_channel_web_widgets_on_website_token", unique: true
  end

  create_table "channel_whatsapp", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "phone_number", null: false
    t.string "provider", default: "default"
    t.jsonb "provider_config", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "message_templates", default: {}
    t.datetime "message_templates_last_updated", precision: nil
    t.jsonb "phone_number_health", default: {}, null: false
    t.datetime "phone_number_health_checked_at"
    t.string "phone_number_health_error", limit: 500
    t.text "business_management_token"
    t.index ["phone_number"], name: "index_channel_whatsapp_on_phone_number", unique: true
    t.index ["phone_number_health_checked_at"], name: "index_channel_whatsapp_on_phone_number_health_checked_at"
  end

  create_table "companies", force: :cascade do |t|
    t.string "name", null: false
    t.string "domain"
    t.text "description"
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "contacts_count"
    t.jsonb "additional_attributes", default: {}
    t.jsonb "custom_attributes", default: {}
    t.datetime "last_activity_at", precision: nil
    t.index ["account_id", "domain"], name: "index_companies_on_account_and_domain", unique: true, where: "(domain IS NOT NULL)"
    t.index ["account_id"], name: "index_companies_on_account_id"
    t.index ["name", "account_id"], name: "index_companies_on_name_and_account_id"
  end

  create_table "contact_inboxes", force: :cascade do |t|
    t.bigint "contact_id"
    t.bigint "inbox_id"
    t.text "source_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "hmac_verified", default: false
    t.string "pubsub_token"
    t.index ["contact_id"], name: "index_contact_inboxes_on_contact_id"
    t.index ["inbox_id", "source_id"], name: "index_contact_inboxes_on_inbox_id_and_source_id", unique: true
    t.index ["inbox_id"], name: "index_contact_inboxes_on_inbox_id"
    t.index ["pubsub_token"], name: "index_contact_inboxes_on_pubsub_token", unique: true
    t.index ["source_id"], name: "index_contact_inboxes_on_source_id"
  end

  create_table "contacts", id: :serial, force: :cascade do |t|
    t.string "name", default: ""
    t.string "email"
    t.string "phone_number"
    t.integer "account_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.jsonb "additional_attributes", default: {}
    t.string "identifier"
    t.jsonb "custom_attributes", default: {}
    t.datetime "last_activity_at", precision: nil
    t.integer "contact_type", default: 0
    t.string "middle_name", default: ""
    t.string "last_name", default: ""
    t.string "location", default: ""
    t.string "country_code", default: ""
    t.boolean "blocked", default: false, null: false
    t.bigint "company_id"
    t.index "lower((email)::text), account_id", name: "index_contacts_on_lower_email_account_id"
    t.index ["account_id", "contact_type"], name: "index_contacts_on_account_id_and_contact_type"
    t.index ["account_id", "email", "phone_number", "identifier"], name: "index_contacts_on_nonempty_fields", where: "(((email)::text <> ''::text) OR ((phone_number)::text <> ''::text) OR ((identifier)::text <> ''::text))"
    t.index ["account_id", "last_activity_at"], name: "index_contacts_on_account_id_and_last_activity_at", order: { last_activity_at: "DESC NULLS LAST" }
    t.index ["account_id"], name: "index_contacts_on_account_id"
    t.index ["account_id"], name: "index_resolved_contact_account_id", where: "(((email)::text <> ''::text) OR ((phone_number)::text <> ''::text) OR ((identifier)::text <> ''::text))"
    t.index ["blocked"], name: "index_contacts_on_blocked"
    t.index ["company_id"], name: "index_contacts_on_company_id"
    t.index ["email", "account_id"], name: "uniq_email_per_account_contact", unique: true
    t.index ["identifier", "account_id"], name: "uniq_identifier_per_account_contact", unique: true
    t.index ["name", "email", "phone_number", "identifier"], name: "index_contacts_on_name_email_phone_number_identifier", opclass: :gin_trgm_ops, using: :gin
    t.index ["phone_number", "account_id"], name: "index_contacts_on_phone_number_and_account_id"
  end

  create_table "conversation_outcomes", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "assistant_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "inbox_id", null: false
    t.datetime "first_captain_reply_at"
    t.datetime "last_captain_reply_at"
    t.integer "captain_reply_count", default: 0, null: false
    t.datetime "first_human_reply_at"
    t.datetime "handoff_at"
    t.string "handoff_reason_category"
    t.datetime "resolved_at"
    t.integer "csat_rating"
    t.datetime "csat_received_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "episode_trigger", default: "initial", null: false
    t.datetime "started_at", null: false
    t.datetime "ended_at"
    t.index ["account_id", "assistant_id", "handoff_at"], name: "idx_conversation_outcomes_on_assistant_handoff_at"
    t.index ["account_id", "assistant_id", "resolved_at"], name: "idx_conversation_outcomes_on_assistant_resolved_at"
    t.index ["account_id", "assistant_id", "started_at"], name: "idx_conversation_outcomes_on_assistant_started_at"
    t.index ["account_id", "conversation_id", "started_at"], name: "idx_conversation_outcomes_unique_boundary", unique: true
    t.index ["account_id", "conversation_id"], name: "idx_conversation_outcomes_initial_episode", unique: true, where: "((episode_trigger)::text = 'initial'::text)"
    t.index ["account_id", "conversation_id"], name: "idx_conversation_outcomes_open_episode", unique: true, where: "(ended_at IS NULL)"
    t.index ["account_id"], name: "index_conversation_outcomes_on_account_id"
    t.index ["assistant_id"], name: "index_conversation_outcomes_on_assistant_id"
    t.index ["conversation_id"], name: "index_conversation_outcomes_on_conversation_id"
    t.index ["inbox_id"], name: "index_conversation_outcomes_on_inbox_id"
  end

  create_table "conversation_participants", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.bigint "conversation_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_conversation_participants_on_account_id"
    t.index ["conversation_id"], name: "index_conversation_participants_on_conversation_id"
    t.index ["user_id", "conversation_id"], name: "index_conversation_participants_on_user_id_and_conversation_id", unique: true
    t.index ["user_id"], name: "index_conversation_participants_on_user_id"
  end

  create_table "conversations", id: :serial, force: :cascade do |t|
    t.integer "account_id", null: false
    t.integer "inbox_id", null: false
    t.integer "status", default: 0, null: false
    t.integer "assignee_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.bigint "contact_id"
    t.integer "display_id", null: false
    t.datetime "contact_last_seen_at", precision: nil
    t.datetime "agent_last_seen_at", precision: nil
    t.jsonb "additional_attributes", default: {}
    t.bigint "contact_inbox_id"
    t.uuid "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.string "identifier"
    t.datetime "last_activity_at", precision: nil, default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.bigint "team_id"
    t.bigint "campaign_id"
    t.datetime "snoozed_until", precision: nil
    t.jsonb "custom_attributes", default: {}
    t.datetime "assignee_last_seen_at", precision: nil
    t.datetime "first_reply_created_at", precision: nil
    t.integer "priority"
    t.bigint "sla_policy_id"
    t.datetime "waiting_since"
    t.text "cached_label_list"
    t.bigint "assignee_agent_bot_id"
    t.string "ai_assignee_type"
    t.datetime "status_changed_at"
    t.index ["account_id", "display_id"], name: "index_conversations_on_account_id_and_display_id", unique: true
    t.index ["account_id", "id"], name: "index_conversations_on_id_and_account_id"
    t.index ["account_id", "inbox_id", "status", "assignee_id"], name: "conv_acid_inbid_stat_asgnid_idx"
    t.index ["account_id", "status", "created_at"], name: "index_conversations_on_account_id_status_created_at"
    t.index ["account_id"], name: "index_conversations_on_account_id"
    t.index ["assignee_id", "account_id"], name: "index_conversations_on_assignee_id_and_account_id"
    t.index ["campaign_id"], name: "index_conversations_on_campaign_id"
    t.index ["contact_id"], name: "index_conversations_on_contact_id"
    t.index ["contact_inbox_id"], name: "index_conversations_on_contact_inbox_id"
    t.index ["created_at"], name: "index_conversations_on_created_at"
    t.index ["first_reply_created_at"], name: "index_conversations_on_first_reply_created_at"
    t.index ["identifier", "account_id"], name: "index_conversations_on_identifier_and_account_id"
    t.index ["inbox_id"], name: "index_conversations_on_inbox_id"
    t.index ["priority"], name: "index_conversations_on_priority"
    t.index ["status", "account_id"], name: "index_conversations_on_status_and_account_id"
    t.index ["status", "priority"], name: "index_conversations_on_status_and_priority"
    t.index ["team_id"], name: "index_conversations_on_team_id"
    t.index ["uuid"], name: "index_conversations_on_uuid", unique: true
    t.index ["waiting_since"], name: "index_conversations_on_waiting_since"
  end

  create_table "copilot_messages", force: :cascade do |t|
    t.bigint "copilot_thread_id", null: false
    t.bigint "account_id", null: false
    t.jsonb "message", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "message_type", default: 0
    t.index ["account_id"], name: "index_copilot_messages_on_account_id"
    t.index ["copilot_thread_id"], name: "index_copilot_messages_on_copilot_thread_id"
  end

  create_table "copilot_threads", force: :cascade do |t|
    t.string "title", null: false
    t.bigint "user_id", null: false
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "assistant_id"
    t.index ["account_id"], name: "index_copilot_threads_on_account_id"
    t.index ["assistant_id"], name: "index_copilot_threads_on_assistant_id"
    t.index ["user_id"], name: "index_copilot_threads_on_user_id"
  end

  create_table "csat_survey_responses", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "message_id", null: false
    t.integer "rating", null: false
    t.text "feedback_message"
    t.bigint "contact_id", null: false
    t.bigint "assigned_agent_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "csat_review_notes"
    t.datetime "review_notes_updated_at"
    t.bigint "review_notes_updated_by_id"
    t.index ["account_id"], name: "index_csat_survey_responses_on_account_id"
    t.index ["assigned_agent_id"], name: "index_csat_survey_responses_on_assigned_agent_id"
    t.index ["contact_id"], name: "index_csat_survey_responses_on_contact_id"
    t.index ["conversation_id"], name: "index_csat_survey_responses_on_conversation_id"
    t.index ["message_id"], name: "index_csat_survey_responses_on_message_id", unique: true
    t.index ["review_notes_updated_by_id"], name: "index_csat_survey_responses_on_review_notes_updated_by_id"
  end

  create_table "custom_attribute_definitions", force: :cascade do |t|
    t.string "attribute_display_name"
    t.string "attribute_key"
    t.integer "attribute_display_type", default: 0
    t.integer "default_value"
    t.integer "attribute_model", default: 0
    t.bigint "account_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "attribute_description"
    t.jsonb "attribute_values", default: []
    t.string "regex_pattern"
    t.string "regex_cue"
    t.index ["account_id"], name: "index_custom_attribute_definitions_on_account_id"
    t.index ["attribute_key", "attribute_model", "account_id"], name: "attribute_key_model_index", unique: true
  end

  create_table "custom_filters", force: :cascade do |t|
    t.string "name", null: false
    t.integer "filter_type", default: 0, null: false
    t.jsonb "query", default: "{}", null: false
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_custom_filters_on_account_id"
    t.index ["user_id"], name: "index_custom_filters_on_user_id"
  end

  create_table "custom_roles", force: :cascade do |t|
    t.string "name"
    t.string "description"
    t.bigint "account_id", null: false
    t.text "permissions", default: [], array: true
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_custom_roles_on_account_id"
  end

  create_table "dashboard_apps", force: :cascade do |t|
    t.string "title", null: false
    t.jsonb "content", default: []
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_dashboard_apps_on_account_id"
    t.index ["user_id"], name: "index_dashboard_apps_on_user_id"
  end

  create_table "data_import_errors", force: :cascade do |t|
    t.bigint "data_import_id", null: false
    t.bigint "data_import_item_id"
    t.string "source_object_type"
    t.string "source_object_id"
    t.string "error_code", null: false
    t.text "message"
    t.jsonb "details", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["data_import_id"], name: "index_data_import_errors_on_data_import_id"
    t.index ["data_import_item_id"], name: "index_data_import_errors_on_data_import_item_id"
    t.index ["source_object_type", "source_object_id"], name: "idx_data_import_errors_on_source"
  end

  create_table "data_import_items", force: :cascade do |t|
    t.bigint "data_import_id", null: false
    t.string "source_provider", null: false
    t.string "source_object_type", null: false
    t.string "source_object_id", null: false
    t.integer "status", default: 0, null: false
    t.string "chatwoot_record_type"
    t.bigint "chatwoot_record_id"
    t.integer "attempt_count", default: 0, null: false
    t.string "last_error_code"
    t.text "last_error_message"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["chatwoot_record_type", "chatwoot_record_id"], name: "idx_data_import_items_on_record"
    t.index ["data_import_id", "source_object_type", "source_object_id"], name: "idx_data_import_items_on_import_and_source", unique: true
    t.index ["data_import_id"], name: "index_data_import_items_on_data_import_id"
    t.index ["source_provider", "source_object_type", "source_object_id"], name: "idx_data_import_items_on_source"
  end

  create_table "data_import_mappings", force: :cascade do |t|
    t.integer "account_id", null: false
    t.bigint "data_import_id", null: false
    t.string "source_provider", null: false
    t.string "source_object_type", null: false
    t.string "source_object_id", null: false
    t.string "chatwoot_record_type", null: false
    t.bigint "chatwoot_record_id", null: false
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "source_provider", "source_object_type", "source_object_id"], name: "idx_data_import_mappings_on_account_and_source", unique: true
    t.index ["chatwoot_record_type", "chatwoot_record_id"], name: "idx_data_import_mappings_on_record"
    t.index ["data_import_id"], name: "index_data_import_mappings_on_data_import_id"
  end

  create_table "data_imports", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "data_type", null: false
    t.integer "status", default: 0, null: false
    t.text "processing_errors"
    t.integer "total_records"
    t.integer "processed_records"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "name"
    t.string "source_type"
    t.string "source_provider"
    t.jsonb "import_types", default: [], null: false
    t.integer "initiated_by_id"
    t.text "access_token"
    t.jsonb "source_metadata", default: {}, null: false
    t.jsonb "stats", default: {}, null: false
    t.jsonb "cursor", default: {}, null: false
    t.datetime "started_at"
    t.datetime "completed_at"
    t.datetime "abandoned_at"
    t.datetime "last_error_at"
    t.index ["account_id"], name: "index_data_imports_on_account_id"
    t.index ["initiated_by_id"], name: "index_data_imports_on_initiated_by_id"
    t.index ["source_provider"], name: "index_data_imports_on_source_provider"
  end

  create_table "email_templates", force: :cascade do |t|
    t.string "name", null: false
    t.text "body", null: false
    t.integer "account_id"
    t.integer "template_type", default: 1
    t.integer "locale", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "inbox_id"
    t.index ["account_id", "name", "template_type", "locale"], name: "index_email_templates_on_account_scope", unique: true, where: "((account_id IS NOT NULL) AND (inbox_id IS NULL))"
    t.index ["inbox_id", "name", "template_type", "locale"], name: "index_email_templates_on_inbox_scope", unique: true, where: "(inbox_id IS NOT NULL)"
    t.index ["inbox_id"], name: "index_email_templates_on_inbox_id"
    t.index ["name", "template_type", "locale"], name: "index_email_templates_on_installation_scope", unique: true, where: "((account_id IS NULL) AND (inbox_id IS NULL))"
  end

  create_table "folders", force: :cascade do |t|
    t.integer "account_id", null: false
    t.integer "category_id", null: false
    t.string "name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "helic3_actividades", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "ticket_id", null: false
    t.bigint "autor_id"
    t.string "autor_nombre"
    t.string "titulo", null: false
    t.text "detalle", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "idx_h3_actividades_account"
    t.index ["autor_id"], name: "idx_h3_actividades_autor"
    t.index ["ticket_id", "created_at"], name: "idx_h3_actividades_ticket_fecha"
  end

  create_table "helic3_agentes", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "codigo", null: false
    t.string "nombre", null: false
    t.text "descripcion"
    t.text "criterio_ruteo"
    t.text "prompt"
    t.string "tono"
    t.string "modelo"
    t.string "horario"
    t.jsonb "herramientas", default: [], null: false
    t.jsonb "politicas", default: {}, null: false
    t.text "politicas_texto"
    t.jsonb "handoff_reglas", default: {}, null: false
    t.integer "confianza_minima"
    t.integer "max_respuestas"
    t.bigint "team_id"
    t.text "mensaje_handoff"
    t.boolean "activo", default: true, null: false
    t.boolean "es_sistema", default: false, null: false
    t.bigint "creado_por_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "activo"], name: "idx_h3ag_account_activo"
    t.index ["account_id", "codigo"], name: "idx_h3ag_account_codigo", unique: true
    t.index ["account_id"], name: "idx_h3ag_account"
    t.index ["creado_por_id"], name: "idx_h3ag_creado_por"
    t.index ["team_id"], name: "idx_h3ag_team"
  end

  create_table "helic3_agentes_bandejas", force: :cascade do |t|
    t.bigint "agente_id", null: false
    t.bigint "inbox_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["agente_id", "inbox_id"], name: "idx_h3agb_agente_inbox", unique: true
    t.index ["agente_id"], name: "idx_h3agb_agente"
    t.index ["inbox_id"], name: "idx_h3agb_inbox"
  end

  create_table "helic3_cargas", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "tipo", null: false
    t.string "nombre_archivo", null: false
    t.string "modo", null: false
    t.bigint "usuario_id"
    t.string "estado", default: "procesando", null: false
    t.integer "filas_leidas", default: 0, null: false
    t.integer "filas_insertadas", default: 0, null: false
    t.integer "filas_actualizadas", default: 0, null: false
    t.integer "filas_omitidas", default: 0, null: false
    t.jsonb "errores", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "anio"
    t.jsonb "tiendas_sin_casar", default: [], null: false
    t.index ["account_id", "tipo"], name: "idx_h3_cargas_account_tipo"
    t.index ["account_id"], name: "idx_h3_cargas_account"
  end

  create_table "helic3_catalogo_categorias", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "nombre", null: false
    t.string "codigo", null: false
    t.integer "posicion", default: 0, null: false
    t.boolean "activo", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "genera_radicado", default: true, null: false
    t.index ["account_id", "codigo"], name: "idx_h3cat_categorias_account_codigo", unique: true
    t.index ["account_id"], name: "idx_h3cat_categorias_account"
    t.check_constraint "codigo::text ~ '^[a-z0-9_]+$'::text", name: "helic3_catalogo_categorias_codigo_slug"
  end

  create_table "helic3_catalogo_coberturas_ciudad", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "nombre", null: false
    t.string "codigo", null: false
    t.integer "posicion", default: 0, null: false
    t.boolean "activo", default: true, null: false
    t.boolean "tecnico_propio", default: false, null: false
    t.string "origen_ruta"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "municipio_id"
    t.index ["account_id", "codigo"], name: "idx_h3cat_coberturas_ciudad_account_codigo", unique: true
    t.index ["account_id"], name: "idx_h3cat_coberturas_ciudad_account"
    t.index ["municipio_id"], name: "idx_h3cat_coberturas_municipio"
    t.check_constraint "codigo::text ~ '^[a-z0-9_]+$'::text", name: "helic3_catalogo_coberturas_ciudad_codigo_slug"
  end

  create_table "helic3_catalogo_detalles_tipificados", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "nombre", null: false
    t.string "codigo", null: false
    t.integer "posicion", default: 0, null: false
    t.boolean "activo", default: true, null: false
    t.bigint "motivo_garantia_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "codigo"], name: "idx_h3cat_detalles_tipificados_account_codigo", unique: true
    t.index ["account_id"], name: "idx_h3cat_detalles_tipificados_account"
    t.index ["motivo_garantia_id"], name: "idx_h3cat_detalles_motivo"
    t.check_constraint "codigo::text ~ '^[a-z0-9_]+$'::text", name: "helic3_catalogo_detalles_tipificados_codigo_slug"
  end

  create_table "helic3_catalogo_etapas_pqr", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "nombre", null: false
    t.string "codigo", null: false
    t.integer "posicion", default: 0, null: false
    t.boolean "activo", default: true, null: false
    t.boolean "detiene_reloj", default: false, null: false
    t.boolean "visible_cliente", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "inicial", default: false, null: false
    t.index ["account_id", "codigo"], name: "idx_h3cat_etapas_pqr_account_codigo", unique: true
    t.index ["account_id"], name: "idx_h3_etapa_inicial_unica", unique: true, where: "inicial"
    t.index ["account_id"], name: "idx_h3cat_etapas_pqr_account"
    t.check_constraint "codigo::text ~ '^[a-z0-9_]+$'::text", name: "helic3_catalogo_etapas_pqr_codigo_slug"
  end

  create_table "helic3_catalogo_formatos", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "nombre", null: false
    t.string "codigo", null: false
    t.integer "posicion", default: 0, null: false
    t.boolean "activo", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "codigo"], name: "idx_h3cat_formatos_account_codigo", unique: true
    t.index ["account_id"], name: "idx_h3cat_formatos_account"
    t.check_constraint "codigo::text ~ '^[a-z0-9_]+$'::text", name: "helic3_catalogo_formatos_codigo_slug"
  end

  create_table "helic3_catalogo_motivos_devolucion", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "nombre", null: false
    t.string "codigo", null: false
    t.integer "posicion", default: 0, null: false
    t.boolean "activo", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "codigo"], name: "idx_h3cat_motivos_devolucion_account_codigo", unique: true
    t.index ["account_id"], name: "idx_h3cat_motivos_devolucion_account"
  end

  create_table "helic3_catalogo_motivos_garantia", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "nombre", null: false
    t.string "codigo", null: false
    t.integer "posicion", default: 0, null: false
    t.boolean "activo", default: true, null: false
    t.string "regla"
    t.integer "parametro_dias"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "codigo"], name: "idx_h3cat_motivos_garantia_account_codigo", unique: true
    t.index ["account_id"], name: "idx_h3cat_motivos_garantia_account"
    t.check_constraint "codigo::text ~ '^[a-z0-9_]+$'::text", name: "helic3_catalogo_motivos_garantia_codigo_slug"
  end

  create_table "helic3_catalogo_motivos_pqr", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "nombre", null: false
    t.string "codigo", null: false
    t.integer "posicion", default: 0, null: false
    t.boolean "activo", default: true, null: false
    t.bigint "categoria_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "abre_garantia", default: 0, null: false
    t.integer "plazo_dias_habiles"
    t.index ["account_id", "codigo"], name: "idx_h3cat_motivos_pqr_account_codigo", unique: true
    t.index ["account_id"], name: "idx_h3cat_motivos_pqr_account"
    t.index ["categoria_id"], name: "idx_h3cat_motivos_pqr_categoria"
    t.check_constraint "codigo::text ~ '^[a-z0-9_]+$'::text", name: "helic3_catalogo_motivos_pqr_codigo_slug"
  end

  create_table "helic3_catalogo_parametros", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "clave", null: false
    t.text "valor", null: false
    t.string "unidad", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "clave"], name: "idx_h3cat_parametros_account_clave", unique: true
    t.index ["account_id"], name: "idx_h3cat_parametros_account"
  end

  create_table "helic3_catalogo_procesos_garantia", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "nombre", null: false
    t.string "codigo", null: false
    t.integer "posicion", default: 0, null: false
    t.boolean "activo", default: true, null: false
    t.integer "plazo_dias_habiles"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "es_terminal", default: false, null: false
    t.bigint "formato_sugerido_id"
    t.index ["account_id", "codigo"], name: "idx_h3cat_procesos_garantia_account_codigo", unique: true
    t.index ["account_id"], name: "idx_h3cat_procesos_garantia_account"
    t.index ["formato_sugerido_id"], name: "idx_h3cat_procesos_garantia_formato_sugerido"
    t.check_constraint "codigo::text ~ '^[a-z0-9_]+$'::text", name: "helic3_catalogo_procesos_garantia_codigo_slug"
  end

  create_table "helic3_catalogo_resultados", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "nombre", null: false
    t.string "codigo", null: false
    t.integer "posicion", default: 0, null: false
    t.boolean "activo", default: true, null: false
    t.boolean "cierra_pqr", default: false, null: false
    t.boolean "abre_garantia", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "aprobacion_humana", default: false, null: false
    t.boolean "requiere_admin", default: true, null: false
    t.index ["account_id", "codigo"], name: "idx_h3cat_resultados_account_codigo", unique: true
    t.index ["account_id"], name: "idx_h3cat_resultados_account"
    t.check_constraint "codigo::text ~ '^[a-z0-9_]+$'::text", name: "helic3_catalogo_resultados_codigo_slug"
  end

  create_table "helic3_catalogo_tipos", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "nombre", null: false
    t.string "codigo", null: false
    t.integer "posicion", default: 0, null: false
    t.boolean "activo", default: true, null: false
    t.integer "plazo_dias_habiles"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "derecho_peticion", default: false, null: false
    t.index ["account_id", "codigo"], name: "idx_h3cat_tipos_account_codigo", unique: true
    t.index ["account_id"], name: "idx_h3cat_tipos_account"
    t.check_constraint "codigo::text ~ '^[a-z0-9_]+$'::text", name: "helic3_catalogo_tipos_codigo_slug"
  end

  create_table "helic3_centro_operacion_alias", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "nombre_alterno", null: false
    t.string "nombre", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "nombre_alterno"], name: "idx_h3_co_alias_account_nombre", unique: true
  end

  create_table "helic3_departamentos", force: :cascade do |t|
    t.string "codigo_dane", limit: 2, null: false
    t.string "nombre", null: false
    t.boolean "activo", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["codigo_dane"], name: "idx_h3_departamentos_codigo_dane", unique: true
  end

  create_table "helic3_devolucion_items", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "devolucion_id", null: false
    t.string "producto_nombre", null: false
    t.string "producto_referencia"
    t.bigint "motivo_devolucion_id"
    t.bigint "detalle_tipificado_id"
    t.bigint "proceso_id"
    t.datetime "resuelto_at"
    t.string "decision"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "idx_h3_ditems_account"
    t.index ["detalle_tipificado_id"], name: "idx_h3_ditems_detalle"
    t.index ["devolucion_id"], name: "idx_h3_ditems_devolucion"
    t.index ["motivo_devolucion_id"], name: "idx_h3_ditems_motivo"
    t.index ["proceso_id"], name: "idx_h3_ditems_proceso"
  end

  create_table "helic3_devoluciones", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "ticket_id", null: false
    t.integer "display_id", null: false
    t.datetime "abierta_at", null: false
    t.datetime "cerrada_at"
    t.integer "presupuesto_dias_habiles"
    t.bigint "cobertura_ciudad_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "display_id"], name: "idx_h3_devoluciones_account_dpid", unique: true
    t.index ["account_id"], name: "idx_h3_devoluciones_account"
    t.index ["cobertura_ciudad_id"], name: "idx_h3_devoluciones_cobertura"
    t.index ["ticket_id"], name: "idx_h3_devoluciones_ticket"
  end

  create_table "helic3_devoluciones_dinero", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "carga_id", null: false
    t.string "nombre"
    t.decimal "valor", precision: 14, scale: 2, null: false
    t.integer "anio", null: false
    t.integer "mes_devolucion", null: false
    t.integer "mes_facturacion"
    t.string "tienda"
    t.string "motivo"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "anio", "mes_devolucion"], name: "idx_h3_dev_dinero_account_periodo"
    t.index ["carga_id"], name: "idx_h3_dev_dinero_carga"
  end

  create_table "helic3_documentos", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "ticket_id", null: false
    t.bigint "garantia_id"
    t.integer "attachment_id"
    t.integer "message_id"
    t.bigint "remitente_user_id"
    t.string "clase", null: false
    t.string "origen", null: false
    t.string "remitente_nombre"
    t.datetime "ocurrido_at", null: false
    t.string "titulo"
    t.text "descripcion"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "idx_h3_documentos_account"
    t.index ["attachment_id"], name: "idx_h3_documentos_attachment"
    t.index ["garantia_id"], name: "idx_h3_documentos_garantia"
    t.index ["message_id"], name: "idx_h3_documentos_message"
    t.index ["remitente_user_id"], name: "idx_h3_documentos_remitente_user"
    t.index ["ticket_id", "attachment_id"], name: "idx_h3_documentos_ticket_attachment_unico", unique: true, where: "(attachment_id IS NOT NULL)"
    t.index ["ticket_id"], name: "idx_h3_documentos_ticket"
  end

  create_table "helic3_erp_consultas", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "cedula", null: false
    t.jsonb "cliente"
    t.jsonb "compras", default: [], null: false
    t.string "estado", null: false
    t.datetime "consultado_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "cedula"], name: "idx_h3_erp_consultas_cta_cedula", unique: true
    t.index ["account_id"], name: "idx_h3_erp_consultas_account"
  end

  create_table "helic3_eventos", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "ticket_id", null: false
    t.bigint "garantia_id"
    t.bigint "actor_id"
    t.string "tipo", null: false
    t.string "origen", null: false
    t.jsonb "payload", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "idx_h3_eventos_account"
    t.index ["actor_id"], name: "idx_h3_eventos_actor"
    t.index ["garantia_id"], name: "idx_h3_eventos_garantia"
    t.index ["ticket_id"], name: "idx_h3_eventos_ticket"
  end

  create_table "helic3_facturas_venta", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "numero_documento", null: false
    t.string "centro_operacion"
    t.date "fecha", null: false
    t.decimal "valor_subtotal", precision: 14, scale: 2, null: false
    t.bigint "carga_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "numero_documento"], name: "idx_h3_facturas_account_numero", unique: true
    t.index ["account_id"], name: "idx_h3_facturas_account"
    t.index ["carga_id"], name: "idx_h3_facturas_carga"
  end

  create_table "helic3_garantia_items", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "garantia_id", null: false
    t.string "producto_nombre", null: false
    t.string "producto_referencia"
    t.bigint "motivo_garantia_id"
    t.bigint "detalle_tipificado_id"
    t.bigint "proceso_id"
    t.datetime "resuelto_at"
    t.string "decision"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "idx_h3_gitems_account"
    t.index ["detalle_tipificado_id"], name: "idx_h3_gitems_detalle"
    t.index ["garantia_id"], name: "idx_h3_gitems_garantia"
    t.index ["motivo_garantia_id"], name: "idx_h3_gitems_motivo"
    t.index ["proceso_id"], name: "idx_h3_gitems_proceso"
  end

  create_table "helic3_garantias", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "ticket_id", null: false
    t.integer "display_id", null: false
    t.datetime "abierta_at", null: false
    t.datetime "cerrada_at"
    t.integer "presupuesto_dias_habiles"
    t.bigint "cobertura_ciudad_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "observacion_cierre"
    t.datetime "observacion_cierre_at"
    t.bigint "observacion_cierre_por_id"
    t.index ["account_id", "display_id"], name: "idx_h3_garantias_account_dpid", unique: true
    t.index ["account_id"], name: "idx_h3_garantias_account"
    t.index ["cobertura_ciudad_id"], name: "idx_h3_garantias_cobertura"
    t.index ["observacion_cierre_por_id"], name: "idx_h3_garantias_obs_cierre_por"
    t.index ["ticket_id"], name: "idx_h3_garantias_ticket"
  end

  create_table "helic3_knowledge_chunks", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "document_id", null: false
    t.text "content", null: false
    t.integer "position", default: 0, null: false
    t.vector "embedding", limit: 1536
    t.jsonb "metadata", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_helic3_knowledge_chunks_on_account_id"
    t.index ["document_id"], name: "index_helic3_knowledge_chunks_on_document_id"
    t.index ["embedding"], name: "idx_helic3_knowledge_chunks_on_embedding", opclass: :vector_cosine_ops, using: :ivfflat
  end

  create_table "helic3_knowledge_documents", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.integer "source_type", default: 0, null: false
    t.string "external_link"
    t.text "content"
    t.string "content_fingerprint"
    t.integer "status", default: 0, null: false
    t.jsonb "metadata", default: {}
    t.datetime "last_ingested_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "external_link"], name: "idx_h3_knowledge_documents_account_external_link", unique: true
    t.index ["status"], name: "index_helic3_knowledge_documents_on_status"
  end

  create_table "helic3_knowledge_faq_suggestions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "conversation_id"
    t.bigint "document_id"
    t.string "question", null: false
    t.text "answer", null: false
    t.integer "status", default: 0, null: false
    t.string "fingerprint", null: false
    t.jsonb "metadata", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "fingerprint"], name: "idx_h3_knowledge_faq_suggestions_account_fingerprint", unique: true
    t.index ["account_id", "status"], name: "index_helic3_knowledge_faq_suggestions_on_account_id_and_status"
    t.index ["account_id"], name: "index_helic3_knowledge_faq_suggestions_on_account_id"
    t.index ["conversation_id"], name: "index_helic3_knowledge_faq_suggestions_on_conversation_id"
  end

  create_table "helic3_migracion_casos", force: :cascade do |t|
    t.bigint "migracion_id", null: false
    t.bigint "account_id", null: false
    t.integer "consecutivo", null: false
    t.bigint "ticket_id"
    t.bigint "garantia_id"
    t.string "resultado", null: false
    t.text "mensaje"
    t.jsonb "ajustes", default: [], null: false
    t.boolean "simulacion", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "idx_h3_migracion_casos_account"
    t.index ["garantia_id"], name: "idx_h3_migracion_casos_garantia"
    t.index ["migracion_id", "consecutivo"], name: "idx_h3_migracion_casos_unico", unique: true
    t.index ["migracion_id"], name: "idx_h3_migracion_casos_migracion"
    t.index ["ticket_id"], name: "idx_h3_migracion_casos_ticket"
  end

  create_table "helic3_migraciones", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "tipo", null: false
    t.string "estado", default: "pendiente", null: false
    t.string "archivo_nombre"
    t.integer "total_leidos", default: 0, null: false
    t.integer "total_ok", default: 0, null: false
    t.integer "total_omitidos", default: 0, null: false
    t.integer "total_fallidos", default: 0, null: false
    t.bigint "subido_por_id"
    t.bigint "confirmado_por_id"
    t.datetime "iniciado_at"
    t.datetime "finalizado_at"
    t.jsonb "conteos", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "mensaje_error"
    t.index ["account_id"], name: "idx_h3_migraciones_account"
    t.index ["confirmado_por_id"], name: "idx_h3_migraciones_confirmado_por"
    t.index ["subido_por_id"], name: "idx_h3_migraciones_subido_por"
  end

  create_table "helic3_municipio_alias", force: :cascade do |t|
    t.bigint "municipio_id", null: false
    t.string "alias_normalizado", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["alias_normalizado"], name: "idx_h3_municipio_alias_normalizado", unique: true
    t.index ["municipio_id"], name: "idx_h3_municipio_alias_municipio"
  end

  create_table "helic3_municipios", force: :cascade do |t|
    t.bigint "departamento_id", null: false
    t.string "codigo_dane", limit: 5, null: false
    t.string "nombre", null: false
    t.boolean "activo", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["codigo_dane"], name: "idx_h3_municipios_codigo_dane", unique: true
    t.index ["departamento_id"], name: "idx_h3_municipios_departamento"
  end

  create_table "helic3_normalizacion_cambios", force: :cascade do |t|
    t.bigint "normalizacion_id", null: false
    t.bigint "ticket_dato_id", null: false
    t.string "ciudad_anterior"
    t.bigint "municipio_anterior_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["normalizacion_id"], name: "idx_h3_normalizacion_cambios_normalizacion"
    t.index ["ticket_dato_id"], name: "idx_h3_normalizacion_cambios_ticket_dato"
  end

  create_table "helic3_normalizaciones", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "estado", default: "aplicando", null: false
    t.jsonb "conteos", default: {}, null: false
    t.text "mensaje_error"
    t.bigint "creada_por_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "idx_h3_normalizaciones_account"
    t.index ["creada_por_id"], name: "idx_h3_normalizaciones_creada_por"
  end

  create_table "helic3_plantillas_correo", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "proceso_garantia_id"
    t.string "disparador", null: false
    t.string "asunto", null: false
    t.text "cuerpo", null: false
    t.boolean "activo", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "proceso_garantia_id"], name: "idx_h3_plantilla_correo_proceso_unico", unique: true, where: "((disparador)::text = 'proceso_garantia'::text)"
    t.index ["account_id"], name: "idx_h3_plantilla_correo_account"
    t.index ["account_id"], name: "idx_h3_plantilla_correo_cierre_unico", unique: true, where: "((disparador)::text = 'cierre_caso'::text)"
    t.check_constraint "disparador::text = 'proceso_garantia'::text AND proceso_garantia_id IS NOT NULL OR disparador::text = 'cierre_caso'::text AND proceso_garantia_id IS NULL", name: "check_h3_plantilla_correo_disparador"
  end

  create_table "helic3_plantillas_formato", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "formato_id", null: false
    t.integer "version", null: false
    t.string "estado", default: "borrador", null: false
    t.jsonb "marcadores", default: [], null: false
    t.bigint "subido_por_id"
    t.string "subido_por_nombre"
    t.datetime "activada_at"
    t.bigint "activada_por_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "idx_h3_plantilla_formato_account"
    t.index ["formato_id", "version"], name: "idx_h3_plantilla_formato_version", unique: true
    t.index ["formato_id"], name: "idx_h3_plantilla_activa_unica", unique: true, where: "((estado)::text = 'activa'::text)"
    t.index ["formato_id"], name: "idx_h3_plantilla_formato_formato"
  end

  create_table "helic3_pqrs_centros_operacion", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "nombre", null: false
    t.boolean "prioritario", default: false, null: false
    t.integer "sla_dias"
    t.boolean "cobertura_tecnica", default: false, null: false
    t.boolean "activo", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "nombre"], name: "index_helic3_pqrs_centros_operacion_on_account_id_and_nombre", unique: true
    t.index ["account_id"], name: "index_helic3_pqrs_centros_operacion_on_account_id"
  end

  create_table "helic3_pqrs_detalles", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "motivo_id", null: false
    t.string "nombre", null: false
    t.boolean "activo", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "motivo_id", "nombre"], name: "idx_h3_pqrs_detalles_account_motivo_nombre", unique: true
    t.index ["account_id"], name: "index_helic3_pqrs_detalles_on_account_id"
    t.index ["motivo_id"], name: "index_helic3_pqrs_detalles_on_motivo_id"
  end

  create_table "helic3_pqrs_motivos", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "nombre", null: false
    t.boolean "activo", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "nombre"], name: "index_helic3_pqrs_motivos_on_account_id_and_nombre", unique: true
    t.index ["account_id"], name: "index_helic3_pqrs_motivos_on_account_id"
  end

  create_table "helic3_pqrs_procesos", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "nombre", null: false
    t.boolean "activo", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "nombre"], name: "index_helic3_pqrs_procesos_on_account_id_and_nombre", unique: true
    t.index ["account_id"], name: "index_helic3_pqrs_procesos_on_account_id"
  end

  create_table "helic3_ticket_datos", force: :cascade do |t|
    t.bigint "ticket_id", null: false
    t.bigint "account_id", null: false
    t.string "cedula"
    t.string "direccion"
    t.string "ciudad"
    t.string "factura_numero"
    t.string "producto_nombre"
    t.bigint "detalle_tipificado_id"
    t.jsonb "fuentes", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "cliente_nombre"
    t.string "cliente_telefono"
    t.string "cliente_email"
    t.string "producto_referencia"
    t.date "factura_fecha"
    t.jsonb "productos", default: [], null: false
    t.string "centro_operacion_id"
    t.string "centro_operacion_compania"
    t.string "centro_operacion_nombre"
    t.string "centro_operacion_ciudad"
    t.bigint "municipio_id"
    t.index ["account_id"], name: "idx_h3_ticket_datos_account"
    t.index ["detalle_tipificado_id"], name: "idx_h3_ticket_datos_detalle"
    t.index ["municipio_id"], name: "idx_h3_ticket_datos_municipio"
    t.index ["ticket_id"], name: "idx_h3_ticket_datos_ticket", unique: true
  end

  create_table "helic3_tickets", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.integer "display_id", null: false
    t.string "title", null: false
    t.text "description"
    t.integer "status", default: 0, null: false
    t.bigint "assignee_id"
    t.bigint "creator_id"
    t.bigint "conversation_id"
    t.datetime "resolved_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "pqrs_tipo"
    t.string "pqrs_categoria"
    t.string "pqrs_prioridad"
    t.jsonb "pqrs_metadata", default: {}
    t.string "pqrs_numero_orden"
    t.bigint "categoria_id"
    t.bigint "tipo_id"
    t.bigint "motivo_pqr_id"
    t.bigint "resultado_id"
    t.bigint "etapa_id"
    t.datetime "radicada_at"
    t.datetime "respondida_at"
    t.datetime "cerrada_at"
    t.datetime "plazo_respuesta_vence_at"
    t.index ["account_id", "display_id"], name: "index_helic3_tickets_on_account_id_and_display_id", unique: true
    t.index ["account_id", "pqrs_tipo"], name: "index_helic3_tickets_on_account_id_and_pqrs_tipo"
    t.index ["account_id", "status"], name: "index_helic3_tickets_on_account_id_and_status"
    t.index ["account_id"], name: "index_helic3_tickets_on_account_id"
    t.index ["assignee_id", "account_id"], name: "index_helic3_tickets_on_assignee_id_and_account_id"
    t.index ["categoria_id"], name: "idx_h3_tickets_categoria"
    t.index ["conversation_id"], name: "index_helic3_tickets_on_conversation_id"
    t.index ["etapa_id"], name: "idx_h3_tickets_etapa"
    t.index ["motivo_pqr_id"], name: "idx_h3_tickets_motivo_pqr"
    t.index ["resultado_id"], name: "idx_h3_tickets_resultado"
    t.index ["tipo_id"], name: "idx_h3_tickets_tipo"
  end

  create_table "inbox_assignment_policies", force: :cascade do |t|
    t.bigint "inbox_id", null: false
    t.bigint "assignment_policy_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["assignment_policy_id"], name: "index_inbox_assignment_policies_on_assignment_policy_id"
    t.index ["inbox_id"], name: "index_inbox_assignment_policies_on_inbox_id", unique: true
  end

  create_table "inbox_capacity_limits", force: :cascade do |t|
    t.bigint "agent_capacity_policy_id", null: false
    t.bigint "inbox_id", null: false
    t.integer "conversation_limit", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["agent_capacity_policy_id", "inbox_id"], name: "idx_on_agent_capacity_policy_id_inbox_id_71c7ec4caf", unique: true
    t.index ["agent_capacity_policy_id"], name: "index_inbox_capacity_limits_on_agent_capacity_policy_id"
    t.index ["inbox_id"], name: "index_inbox_capacity_limits_on_inbox_id"
  end

  create_table "inbox_members", id: :serial, force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "inbox_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["inbox_id", "user_id"], name: "index_inbox_members_on_inbox_id_and_user_id", unique: true
    t.index ["inbox_id"], name: "index_inbox_members_on_inbox_id"
  end

  create_table "inboxes", id: :serial, force: :cascade do |t|
    t.integer "channel_id", null: false
    t.integer "account_id", null: false
    t.string "name", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "channel_type"
    t.boolean "enable_auto_assignment", default: true
    t.boolean "greeting_enabled", default: false
    t.string "greeting_message"
    t.string "email_address"
    t.boolean "working_hours_enabled", default: false
    t.string "out_of_office_message"
    t.string "timezone", default: "UTC"
    t.boolean "enable_email_collect", default: true
    t.boolean "csat_survey_enabled", default: false
    t.boolean "allow_messages_after_resolved", default: true
    t.jsonb "auto_assignment_config", default: {}
    t.boolean "lock_to_single_conversation", default: false, null: false
    t.bigint "portal_id"
    t.integer "sender_name_type", default: 0, null: false
    t.string "business_name"
    t.jsonb "csat_config", default: {}, null: false
    t.index ["account_id"], name: "index_inboxes_on_account_id"
    t.index ["channel_id", "channel_type"], name: "index_inboxes_on_channel_id_and_channel_type"
    t.index ["portal_id"], name: "index_inboxes_on_portal_id"
  end

  create_table "installation_configs", force: :cascade do |t|
    t.string "name", null: false
    t.jsonb "serialized_value", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "locked", default: true, null: false
    t.index ["name", "created_at"], name: "index_installation_configs_on_name_and_created_at", unique: true
    t.index ["name"], name: "index_installation_configs_on_name", unique: true
  end

  create_table "integrations_hooks", force: :cascade do |t|
    t.integer "status", default: 1
    t.integer "inbox_id"
    t.integer "account_id"
    t.string "app_id"
    t.integer "hook_type", default: 0
    t.string "reference_id"
    t.string "access_token"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "settings", default: {}
  end

  create_table "labels", force: :cascade do |t|
    t.string "title"
    t.text "description"
    t.string "color", default: "#1f93ff", null: false
    t.boolean "show_on_sidebar"
    t.bigint "account_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_labels_on_account_id"
    t.index ["title", "account_id"], name: "index_labels_on_title_and_account_id", unique: true
  end

  create_table "leaves", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.date "start_date", null: false
    t.date "end_date", null: false
    t.integer "leave_type", default: 0, null: false
    t.integer "status", default: 0, null: false
    t.text "reason"
    t.bigint "approved_by_id"
    t.datetime "approved_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "status"], name: "index_leaves_on_account_id_and_status"
    t.index ["account_id"], name: "index_leaves_on_account_id"
    t.index ["approved_by_id"], name: "index_leaves_on_approved_by_id"
    t.index ["user_id"], name: "index_leaves_on_user_id"
  end

  create_table "macros", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.integer "visibility", default: 0
    t.bigint "created_by_id"
    t.bigint "updated_by_id"
    t.jsonb "actions", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_macros_on_account_id"
  end

  create_table "mentions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "account_id", null: false
    t.datetime "mentioned_at", precision: nil, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_mentions_on_account_id"
    t.index ["conversation_id"], name: "index_mentions_on_conversation_id"
    t.index ["user_id", "conversation_id"], name: "index_mentions_on_user_id_and_conversation_id", unique: true
    t.index ["user_id"], name: "index_mentions_on_user_id"
  end

  create_table "messages", id: :serial, force: :cascade do |t|
    t.text "content"
    t.integer "account_id", null: false
    t.integer "inbox_id", null: false
    t.integer "conversation_id", null: false
    t.integer "message_type", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "private", default: false, null: false
    t.integer "status", default: 0
    t.text "source_id"
    t.integer "content_type", default: 0, null: false
    t.json "content_attributes", default: {}
    t.string "sender_type"
    t.bigint "sender_id"
    t.jsonb "external_source_ids", default: {}
    t.jsonb "additional_attributes", default: {}
    t.text "processed_message_content"
    t.jsonb "sentiment", default: {}
    t.index "((additional_attributes -> 'campaign_id'::text))", name: "index_messages_on_additional_attributes_campaign_id", using: :gin
    t.index ["account_id", "content_type", "created_at"], name: "idx_messages_account_content_created"
    t.index ["account_id", "created_at", "message_type"], name: "index_messages_on_account_created_type"
    t.index ["account_id", "inbox_id"], name: "index_messages_on_account_id_and_inbox_id"
    t.index ["account_id"], name: "index_messages_on_account_id"
    t.index ["content"], name: "index_messages_on_content", opclass: :gin_trgm_ops, using: :gin
    t.index ["conversation_id", "account_id", "message_type", "created_at"], name: "index_messages_on_conversation_account_type_created"
    t.index ["conversation_id"], name: "index_messages_on_conversation_id"
    t.index ["created_at"], name: "index_messages_on_created_at"
    t.index ["inbox_id"], name: "index_messages_on_inbox_id"
    t.index ["sender_type", "sender_id", "created_at"], name: "index_messages_on_sender_and_created"
    t.index ["sender_type", "sender_id"], name: "index_messages_on_sender_type_and_sender_id"
    t.index ["source_id"], name: "index_messages_on_source_id"
  end

  create_table "notes", force: :cascade do |t|
    t.text "content", null: false
    t.bigint "account_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_notes_on_account_id"
    t.index ["contact_id"], name: "index_notes_on_contact_id"
    t.index ["user_id"], name: "index_notes_on_user_id"
  end

  create_table "notification_settings", force: :cascade do |t|
    t.integer "account_id"
    t.integer "user_id"
    t.integer "email_flags", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "push_flags", default: 0, null: false
    t.index ["account_id", "user_id"], name: "by_account_user", unique: true
  end

  create_table "notification_subscriptions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.integer "subscription_type", null: false
    t.jsonb "subscription_attributes", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "identifier"
    t.index ["identifier"], name: "index_notification_subscriptions_on_identifier", unique: true
    t.index ["user_id"], name: "index_notification_subscriptions_on_user_id"
  end

  create_table "notifications", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.integer "notification_type", null: false
    t.string "primary_actor_type", null: false
    t.bigint "primary_actor_id", null: false
    t.string "secondary_actor_type"
    t.bigint "secondary_actor_id"
    t.datetime "read_at", precision: nil
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "snoozed_until"
    t.datetime "last_activity_at", default: -> { "CURRENT_TIMESTAMP" }
    t.jsonb "meta", default: {}
    t.index ["account_id"], name: "index_notifications_on_account_id"
    t.index ["last_activity_at"], name: "index_notifications_on_last_activity_at"
    t.index ["primary_actor_type", "primary_actor_id"], name: "uniq_primary_actor_per_account_notifications"
    t.index ["secondary_actor_type", "secondary_actor_id"], name: "uniq_secondary_actor_per_account_notifications"
    t.index ["user_id", "account_id", "snoozed_until", "read_at"], name: "idx_notifications_performance"
    t.index ["user_id"], name: "index_notifications_on_user_id"
  end

  create_table "platform_app_permissibles", force: :cascade do |t|
    t.bigint "platform_app_id", null: false
    t.string "permissible_type", null: false
    t.bigint "permissible_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["permissible_type", "permissible_id"], name: "index_platform_app_permissibles_on_permissibles"
    t.index ["platform_app_id", "permissible_id", "permissible_type"], name: "unique_permissibles_index", unique: true
    t.index ["platform_app_id"], name: "index_platform_app_permissibles_on_platform_app_id"
  end

  create_table "platform_apps", force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "platform_banners", force: :cascade do |t|
    t.text "banner_message", null: false
    t.integer "banner_type", default: 0, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "portals", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "name", null: false
    t.string "slug", null: false
    t.string "custom_domain"
    t.string "color"
    t.string "homepage_link"
    t.string "page_title"
    t.text "header_text"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "config", default: {"allowed_locales" => ["en"]}
    t.boolean "archived", default: false
    t.bigint "channel_web_widget_id"
    t.jsonb "ssl_settings", default: {}, null: false
    t.index ["channel_web_widget_id"], name: "index_portals_on_channel_web_widget_id"
    t.index ["custom_domain"], name: "index_portals_on_custom_domain", unique: true
    t.index ["slug"], name: "index_portals_on_slug", unique: true
  end

  create_table "portals_members", id: false, force: :cascade do |t|
    t.bigint "portal_id", null: false
    t.bigint "user_id", null: false
    t.index ["portal_id", "user_id"], name: "index_portals_members_on_portal_id_and_user_id", unique: true
    t.index ["portal_id"], name: "index_portals_members_on_portal_id"
    t.index ["user_id"], name: "index_portals_members_on_user_id"
  end

  create_table "related_categories", force: :cascade do |t|
    t.bigint "category_id"
    t.bigint "related_category_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["category_id", "related_category_id"], name: "index_related_categories_on_category_id_and_related_category_id", unique: true
    t.index ["related_category_id", "category_id"], name: "index_related_categories_on_related_category_id_and_category_id", unique: true
  end

  create_table "reporting_events", force: :cascade do |t|
    t.string "name"
    t.float "value"
    t.integer "account_id"
    t.integer "inbox_id"
    t.integer "user_id"
    t.integer "conversation_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.float "value_in_business_hours"
    t.datetime "event_start_time", precision: nil
    t.datetime "event_end_time", precision: nil
    t.index ["account_id", "name", "created_at"], name: "reporting_events__account_id__name__created_at"
    t.index ["account_id", "name", "inbox_id", "created_at"], name: "index_reporting_events_for_response_distribution"
    t.index ["account_id"], name: "index_reporting_events_on_account_id"
    t.index ["conversation_id"], name: "index_reporting_events_on_conversation_id"
    t.index ["created_at"], name: "index_reporting_events_on_created_at"
    t.index ["inbox_id"], name: "index_reporting_events_on_inbox_id"
    t.index ["name"], name: "index_reporting_events_on_name"
    t.index ["user_id"], name: "index_reporting_events_on_user_id"
  end

  create_table "reporting_events_rollups", force: :cascade do |t|
    t.integer "account_id", null: false
    t.date "date", null: false
    t.string "dimension_type", null: false
    t.bigint "dimension_id", null: false
    t.string "metric", null: false
    t.bigint "count", default: 0, null: false
    t.float "sum_value", default: 0.0, null: false
    t.float "sum_value_business_hours", default: 0.0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "date", "dimension_type", "dimension_id", "metric"], name: "index_rollup_unique_key", unique: true
    t.index ["account_id", "dimension_type", "date"], name: "index_rollup_summary"
    t.index ["account_id", "metric", "date"], name: "index_rollup_timeseries"
  end

  create_table "sla_events", force: :cascade do |t|
    t.bigint "applied_sla_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "account_id", null: false
    t.bigint "sla_policy_id", null: false
    t.bigint "inbox_id", null: false
    t.integer "event_type"
    t.jsonb "meta", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_sla_events_on_account_id"
    t.index ["applied_sla_id"], name: "index_sla_events_on_applied_sla_id"
    t.index ["conversation_id"], name: "index_sla_events_on_conversation_id"
    t.index ["inbox_id"], name: "index_sla_events_on_inbox_id"
    t.index ["sla_policy_id"], name: "index_sla_events_on_sla_policy_id"
  end

  create_table "sla_policies", force: :cascade do |t|
    t.string "name", null: false
    t.float "first_response_time_threshold"
    t.float "next_response_time_threshold"
    t.boolean "only_during_business_hours", default: false
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "description"
    t.float "resolution_time_threshold"
    t.index ["account_id"], name: "index_sla_policies_on_account_id"
  end

  create_table "taggings", id: :serial, force: :cascade do |t|
    t.integer "tag_id"
    t.string "taggable_type"
    t.integer "taggable_id"
    t.string "tagger_type"
    t.integer "tagger_id"
    t.string "context", limit: 128
    t.datetime "created_at", precision: nil
    t.index ["context"], name: "index_taggings_on_context"
    t.index ["tag_id", "taggable_id", "taggable_type", "context", "tagger_id", "tagger_type"], name: "taggings_idx", unique: true
    t.index ["tag_id"], name: "index_taggings_on_tag_id"
    t.index ["taggable_id", "taggable_type", "context"], name: "index_taggings_on_taggable_id_and_taggable_type_and_context"
    t.index ["taggable_id", "taggable_type", "tagger_id", "context"], name: "taggings_idy"
    t.index ["taggable_id"], name: "index_taggings_on_taggable_id"
    t.index ["taggable_type"], name: "index_taggings_on_taggable_type"
    t.index ["tagger_id", "tagger_type"], name: "index_taggings_on_tagger_id_and_tagger_type"
    t.index ["tagger_id"], name: "index_taggings_on_tagger_id"
  end

  create_table "tags", id: :serial, force: :cascade do |t|
    t.string "name"
    t.integer "taggings_count", default: 0
    t.index "lower((name)::text) gin_trgm_ops", name: "tags_name_trgm_idx", using: :gin
    t.index ["name"], name: "index_tags_on_name", unique: true
  end

  create_table "team_members", force: :cascade do |t|
    t.bigint "team_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["team_id", "user_id"], name: "index_team_members_on_team_id_and_user_id", unique: true
    t.index ["team_id"], name: "index_team_members_on_team_id"
    t.index ["user_id"], name: "index_team_members_on_user_id"
  end

  create_table "teams", force: :cascade do |t|
    t.string "name", null: false
    t.text "description"
    t.boolean "allow_auto_assign", default: true
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "icon", default: ""
    t.string "icon_color", default: ""
    t.index ["account_id"], name: "index_teams_on_account_id"
    t.index ["name", "account_id"], name: "index_teams_on_name_and_account_id", unique: true
  end

  create_table "user_sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "client_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.string "browser_name"
    t.string "browser_version"
    t.string "device_name"
    t.string "platform_name"
    t.string "platform_version"
    t.string "city"
    t.string "country"
    t.string "country_code"
    t.datetime "last_activity_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "client_id"], name: "index_user_sessions_on_user_id_and_client_id", unique: true
    t.index ["user_id"], name: "index_user_sessions_on_user_id"
  end

  create_table "users", id: :serial, force: :cascade do |t|
    t.string "provider", default: "email", null: false
    t.string "uid", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at", precision: nil
    t.datetime "remember_created_at", precision: nil
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "current_sign_in_at", precision: nil
    t.datetime "last_sign_in_at", precision: nil
    t.string "current_sign_in_ip"
    t.string "last_sign_in_ip"
    t.string "confirmation_token"
    t.datetime "confirmed_at", precision: nil
    t.datetime "confirmation_sent_at", precision: nil
    t.string "unconfirmed_email"
    t.string "name", null: false
    t.string "display_name"
    t.string "email"
    t.json "tokens"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "pubsub_token"
    t.integer "availability", default: 0
    t.jsonb "ui_settings", default: {}
    t.jsonb "custom_attributes", default: {}
    t.string "type"
    t.text "message_signature"
    t.string "otp_secret"
    t.integer "consumed_timestep"
    t.boolean "otp_required_for_login", default: false
    t.text "otp_backup_codes"
    t.index ["email"], name: "index_users_on_email"
    t.index ["otp_required_for_login"], name: "index_users_on_otp_required_for_login"
    t.index ["otp_secret"], name: "index_users_on_otp_secret", unique: true
    t.index ["pubsub_token"], name: "index_users_on_pubsub_token", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["uid", "provider"], name: "index_users_on_uid_and_provider", unique: true
  end

  create_table "webhooks", force: :cascade do |t|
    t.integer "account_id"
    t.integer "inbox_id"
    t.text "url"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "webhook_type", default: 0
    t.jsonb "subscriptions", default: ["conversation_status_changed", "conversation_updated", "conversation_created", "contact_created", "contact_updated", "message_created", "message_updated", "webwidget_triggered"]
    t.string "name"
    t.string "secret"
    t.index ["account_id", "url"], name: "index_webhooks_on_account_id_and_url", unique: true
  end

  create_table "working_hours", force: :cascade do |t|
    t.bigint "inbox_id"
    t.bigint "account_id"
    t.integer "day_of_week", null: false
    t.boolean "closed_all_day", default: false
    t.integer "open_hour"
    t.integer "open_minutes"
    t.integer "close_hour"
    t.integer "close_minutes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "open_all_day", default: false
    t.index ["account_id"], name: "index_working_hours_on_account_id"
    t.index ["inbox_id"], name: "index_working_hours_on_inbox_id"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "campaign_recipients", "accounts", on_delete: :cascade
  add_foreign_key "campaign_recipients", "campaigns", on_delete: :cascade
  add_foreign_key "campaign_recipients", "contacts", on_delete: :cascade
  add_foreign_key "campaign_recipients", "inboxes", on_delete: :cascade
  add_foreign_key "helic3_actividades", "accounts"
  add_foreign_key "helic3_actividades", "helic3_tickets", column: "ticket_id", on_delete: :cascade
  add_foreign_key "helic3_actividades", "users", column: "autor_id", on_delete: :nullify
  add_foreign_key "helic3_agentes", "accounts", on_delete: :cascade
  add_foreign_key "helic3_agentes", "teams", on_delete: :nullify
  add_foreign_key "helic3_agentes", "users", column: "creado_por_id", on_delete: :nullify
  add_foreign_key "helic3_agentes_bandejas", "helic3_agentes", column: "agente_id", on_delete: :cascade
  add_foreign_key "helic3_agentes_bandejas", "inboxes", on_delete: :cascade
  add_foreign_key "helic3_cargas", "users", column: "usuario_id", on_delete: :nullify
  add_foreign_key "helic3_catalogo_coberturas_ciudad", "helic3_municipios", column: "municipio_id"
  add_foreign_key "helic3_catalogo_detalles_tipificados", "helic3_catalogo_motivos_garantia", column: "motivo_garantia_id"
  add_foreign_key "helic3_catalogo_formatos", "accounts"
  add_foreign_key "helic3_catalogo_motivos_pqr", "helic3_catalogo_categorias", column: "categoria_id"
  add_foreign_key "helic3_catalogo_procesos_garantia", "helic3_catalogo_formatos", column: "formato_sugerido_id", on_delete: :nullify
  add_foreign_key "helic3_centro_operacion_alias", "accounts"
  add_foreign_key "helic3_devolucion_items", "helic3_catalogo_detalles_tipificados", column: "detalle_tipificado_id"
  add_foreign_key "helic3_devolucion_items", "helic3_catalogo_motivos_devolucion", column: "motivo_devolucion_id"
  add_foreign_key "helic3_devolucion_items", "helic3_catalogo_procesos_garantia", column: "proceso_id"
  add_foreign_key "helic3_devolucion_items", "helic3_devoluciones", column: "devolucion_id"
  add_foreign_key "helic3_devoluciones", "helic3_catalogo_coberturas_ciudad", column: "cobertura_ciudad_id"
  add_foreign_key "helic3_devoluciones", "helic3_tickets", column: "ticket_id"
  add_foreign_key "helic3_devoluciones_dinero", "accounts"
  add_foreign_key "helic3_devoluciones_dinero", "helic3_cargas", column: "carga_id"
  add_foreign_key "helic3_documentos", "accounts"
  add_foreign_key "helic3_documentos", "attachments", on_delete: :nullify
  add_foreign_key "helic3_documentos", "helic3_garantias", column: "garantia_id"
  add_foreign_key "helic3_documentos", "helic3_tickets", column: "ticket_id"
  add_foreign_key "helic3_documentos", "messages", on_delete: :nullify
  add_foreign_key "helic3_documentos", "users", column: "remitente_user_id", on_delete: :nullify
  add_foreign_key "helic3_erp_consultas", "accounts"
  add_foreign_key "helic3_eventos", "accounts"
  add_foreign_key "helic3_eventos", "helic3_garantias", column: "garantia_id"
  add_foreign_key "helic3_eventos", "helic3_tickets", column: "ticket_id"
  add_foreign_key "helic3_eventos", "users", column: "actor_id", on_delete: :nullify
  add_foreign_key "helic3_facturas_venta", "helic3_cargas", column: "carga_id"
  add_foreign_key "helic3_garantia_items", "helic3_catalogo_detalles_tipificados", column: "detalle_tipificado_id"
  add_foreign_key "helic3_garantia_items", "helic3_catalogo_motivos_garantia", column: "motivo_garantia_id"
  add_foreign_key "helic3_garantia_items", "helic3_catalogo_procesos_garantia", column: "proceso_id"
  add_foreign_key "helic3_garantia_items", "helic3_garantias", column: "garantia_id"
  add_foreign_key "helic3_garantias", "helic3_catalogo_coberturas_ciudad", column: "cobertura_ciudad_id"
  add_foreign_key "helic3_garantias", "helic3_tickets", column: "ticket_id"
  add_foreign_key "helic3_garantias", "users", column: "observacion_cierre_por_id", on_delete: :nullify
  add_foreign_key "helic3_migracion_casos", "accounts"
  add_foreign_key "helic3_migracion_casos", "helic3_garantias", column: "garantia_id", on_delete: :nullify
  add_foreign_key "helic3_migracion_casos", "helic3_migraciones", column: "migracion_id", on_delete: :cascade
  add_foreign_key "helic3_migracion_casos", "helic3_tickets", column: "ticket_id", on_delete: :nullify
  add_foreign_key "helic3_migraciones", "accounts"
  add_foreign_key "helic3_migraciones", "users", column: "confirmado_por_id", on_delete: :nullify
  add_foreign_key "helic3_migraciones", "users", column: "subido_por_id", on_delete: :nullify
  add_foreign_key "helic3_municipio_alias", "helic3_municipios", column: "municipio_id"
  add_foreign_key "helic3_municipios", "helic3_departamentos", column: "departamento_id"
  add_foreign_key "helic3_normalizacion_cambios", "helic3_normalizaciones", column: "normalizacion_id"
  add_foreign_key "helic3_normalizacion_cambios", "helic3_ticket_datos", column: "ticket_dato_id", on_delete: :cascade
  add_foreign_key "helic3_normalizaciones", "accounts"
  add_foreign_key "helic3_normalizaciones", "users", column: "creada_por_id", on_delete: :nullify
  add_foreign_key "helic3_plantillas_correo", "accounts"
  add_foreign_key "helic3_plantillas_correo", "helic3_catalogo_procesos_garantia", column: "proceso_garantia_id"
  add_foreign_key "helic3_plantillas_formato", "accounts"
  add_foreign_key "helic3_plantillas_formato", "helic3_catalogo_formatos", column: "formato_id"
  add_foreign_key "helic3_plantillas_formato", "users", column: "activada_por_id", on_delete: :nullify
  add_foreign_key "helic3_plantillas_formato", "users", column: "subido_por_id", on_delete: :nullify
  add_foreign_key "helic3_pqrs_detalles", "helic3_pqrs_motivos", column: "motivo_id"
  add_foreign_key "helic3_ticket_datos", "accounts"
  add_foreign_key "helic3_ticket_datos", "helic3_catalogo_detalles_tipificados", column: "detalle_tipificado_id"
  add_foreign_key "helic3_ticket_datos", "helic3_municipios", column: "municipio_id"
  add_foreign_key "helic3_ticket_datos", "helic3_tickets", column: "ticket_id"
  add_foreign_key "helic3_tickets", "helic3_catalogo_categorias", column: "categoria_id"
  add_foreign_key "helic3_tickets", "helic3_catalogo_etapas_pqr", column: "etapa_id"
  add_foreign_key "helic3_tickets", "helic3_catalogo_motivos_pqr", column: "motivo_pqr_id"
  add_foreign_key "helic3_tickets", "helic3_catalogo_resultados", column: "resultado_id"
  add_foreign_key "helic3_tickets", "helic3_catalogo_tipos", column: "tipo_id"
  add_foreign_key "inboxes", "portals"
  add_foreign_key "user_sessions", "users"
  # no candidate create_trigger statement could be found, creating an adapter-specific one
  execute(<<-SQL)
CREATE OR REPLACE FUNCTION public.helic3_devoluciones_before_insert_row_tr()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    EXECUTE format('CREATE SEQUENCE IF NOT EXISTS helic3_devolucion_dpid_seq_%s START WITH %s', NEW.account_id, COALESCE((SELECT valor::integer FROM helic3_catalogo_parametros WHERE account_id = NEW.account_id AND clave = 'radicado_devolucion_inicio'), 1)); NEW.display_id := nextval('helic3_devolucion_dpid_seq_' || NEW.account_id);
    RETURN NEW;
END;
$function$
  SQL

  # no candidate create_trigger statement could be found, creating an adapter-specific one
  execute("CREATE TRIGGER helic3_devoluciones_before_insert_row_tr BEFORE INSERT ON \"helic3_devoluciones\" FOR EACH ROW EXECUTE FUNCTION helic3_devoluciones_before_insert_row_tr()")

  # no candidate create_trigger statement could be found, creating an adapter-specific one
  execute(<<-SQL)
CREATE OR REPLACE FUNCTION public.helic3_garantias_before_insert_row_tr()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    EXECUTE format('CREATE SEQUENCE IF NOT EXISTS helic3_garantia_dpid_seq_%s START WITH %s', NEW.account_id, COALESCE((SELECT valor::integer FROM helic3_catalogo_parametros WHERE account_id = NEW.account_id AND clave = 'radicado_garantia_inicio'), 1)); NEW.display_id := nextval('helic3_garantia_dpid_seq_' || NEW.account_id);
    RETURN NEW;
END;
$function$
  SQL

  # no candidate create_trigger statement could be found, creating an adapter-specific one
  execute("CREATE TRIGGER helic3_garantias_before_insert_row_tr BEFORE INSERT ON \"helic3_garantias\" FOR EACH ROW EXECUTE FUNCTION helic3_garantias_before_insert_row_tr()")

  # no candidate create_trigger statement could be found, creating an adapter-specific one
  execute(<<-SQL)
CREATE OR REPLACE FUNCTION public.helic3_ticket_dpid_before_insert()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    execute format('create sequence IF NOT EXISTS helic3_ticket_dpid_seq_%s', NEW.id);
    RETURN NULL;
END;
$function$
  SQL

  # no candidate create_trigger statement could be found, creating an adapter-specific one
  execute("CREATE TRIGGER helic3_ticket_dpid_before_insert AFTER INSERT ON \"accounts\" FOR EACH ROW EXECUTE FUNCTION helic3_ticket_dpid_before_insert()")

  # no candidate create_trigger statement could be found, creating an adapter-specific one
  execute(<<-SQL)
CREATE OR REPLACE FUNCTION public.helic3_tickets_before_insert_row_tr()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    NEW.display_id := nextval('helic3_ticket_dpid_seq_' || NEW.account_id);
    RETURN NEW;
END;
$function$
  SQL

  # no candidate create_trigger statement could be found, creating an adapter-specific one
  execute("CREATE TRIGGER helic3_tickets_before_insert_row_tr BEFORE INSERT ON \"helic3_tickets\" FOR EACH ROW EXECUTE FUNCTION helic3_tickets_before_insert_row_tr()")

  create_trigger("accounts_after_insert_row_tr", :generated => true, :compatibility => 1).
      on("accounts").
      after(:insert).
      for_each(:row) do
    "execute format('create sequence IF NOT EXISTS conv_dpid_seq_%s', NEW.id);"
  end

  create_trigger("conversations_before_insert_row_tr", :generated => true, :compatibility => 1).
      on("conversations").
      before(:insert).
      for_each(:row) do
    "NEW.display_id := nextval('conv_dpid_seq_' || NEW.account_id);"
  end

  create_trigger("camp_dpid_before_insert", :generated => true, :compatibility => 1).
      on("accounts").
      name("camp_dpid_before_insert").
      after(:insert).
      for_each(:row) do
    "execute format('create sequence IF NOT EXISTS camp_dpid_seq_%s', NEW.id);"
  end

  create_trigger("campaigns_before_insert_row_tr", :generated => true, :compatibility => 1).
      on("campaigns").
      before(:insert).
      for_each(:row) do
    "NEW.display_id := nextval('camp_dpid_seq_' || NEW.account_id);"
  end

end
