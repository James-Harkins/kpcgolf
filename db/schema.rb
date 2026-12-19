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

ActiveRecord::Schema[8.1].define(version: 2026_12_19_010000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "accounts", force: :cascade do |t|
    t.string "email", null: false
    t.string "password_digest", null: false
    t.string "reset_digest"
    t.datetime "reset_sent_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "first_name", null: false
    t.string "last_name"
    t.datetime "confirmed_at"
    t.string "confirmation_digest"
    t.datetime "confirmation_sent_at"
    t.index ["email"], name: "index_accounts_on_email", unique: true
  end

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "bed_alert_opt_outs", force: :cascade do |t|
    t.bigint "golfer_id", null: false
    t.bigint "trip_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["golfer_id", "trip_id"], name: "index_bed_alert_opt_outs_on_golfer_id_and_trip_id", unique: true
    t.index ["golfer_id"], name: "index_bed_alert_opt_outs_on_golfer_id"
    t.index ["trip_id"], name: "index_bed_alert_opt_outs_on_trip_id"
  end

  create_table "bedrooms", force: :cascade do |t|
    t.bigint "house_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["house_id"], name: "index_bedrooms_on_house_id"
  end

  create_table "beds", force: :cascade do |t|
    t.bigint "bedroom_id", null: false
    t.string "description"
    t.integer "capacity", default: 1, null: false
    t.integer "rank", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["bedroom_id"], name: "index_beds_on_bedroom_id"
  end

  create_table "club_unlocks", force: :cascade do |t|
    t.bigint "club_id", null: false
    t.string "feature", null: false
    t.boolean "comped", default: false, null: false
    t.integer "price_cents", default: 0, null: false
    t.datetime "purchased_at"
    t.bigint "purchased_by_id"
    t.string "stripe_checkout_session_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["club_id", "feature"], name: "index_club_unlocks_on_club_id_and_feature", unique: true
    t.index ["club_id"], name: "index_club_unlocks_on_club_id"
    t.index ["purchased_by_id"], name: "index_club_unlocks_on_purchased_by_id"
  end

  create_table "clubs", force: :cascade do |t|
    t.string "name", null: false
    t.string "slug", null: false
    t.string "invite_token", null: false
    t.string "treasurer_venmo"
    t.string "treasurer_paypal"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "treasurer_id"
    t.string "stripe_account_id"
    t.boolean "stripe_charges_enabled", default: false, null: false
    t.boolean "uses_nicknames", default: true, null: false
    t.index ["invite_token"], name: "index_clubs_on_invite_token", unique: true
    t.index ["slug"], name: "index_clubs_on_slug", unique: true
    t.index ["treasurer_id"], name: "index_clubs_on_treasurer_id"
  end

  create_table "concierge_inquiries", force: :cascade do |t|
    t.string "name", null: false
    t.string "email", null: false
    t.string "group_size"
    t.text "message", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "status", default: "new", null: false
    t.text "notes"
    t.datetime "status_changed_at"
  end

  create_table "courses", force: :cascade do |t|
    t.bigint "club_id", null: false
    t.string "name", null: false
    t.string "address"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "region"
    t.index ["club_id"], name: "index_courses_on_club_id"
  end

  create_table "expenses", force: :cascade do |t|
    t.bigint "trip_id", null: false
    t.bigint "golfer_id", null: false
    t.string "description", null: false
    t.decimal "amount", precision: 10, scale: 2, default: "0.0", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "stripe_fee", default: false, null: false
    t.index ["golfer_id"], name: "index_expenses_on_golfer_id"
    t.index ["trip_id"], name: "index_expenses_on_trip_id"
  end

  create_table "golfer_nights", force: :cascade do |t|
    t.bigint "golfer_id", null: false
    t.bigint "night_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["golfer_id", "night_id"], name: "index_golfer_nights_on_golfer_id_and_night_id", unique: true
    t.index ["golfer_id"], name: "index_golfer_nights_on_golfer_id"
    t.index ["night_id"], name: "index_golfer_nights_on_night_id"
  end

  create_table "golfer_rounds", force: :cascade do |t|
    t.bigint "golfer_id", null: false
    t.bigint "round_id", null: false
    t.integer "score"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["golfer_id", "round_id"], name: "index_golfer_rounds_on_golfer_id_and_round_id", unique: true
    t.index ["golfer_id"], name: "index_golfer_rounds_on_golfer_id"
    t.index ["round_id"], name: "index_golfer_rounds_on_round_id"
  end

  create_table "golfer_trips", force: :cascade do |t|
    t.bigint "golfer_id", null: false
    t.bigint "trip_id", null: false
    t.decimal "cost", precision: 10, scale: 2, default: "0.0", null: false
    t.decimal "balance", precision: 10, scale: 2, default: "0.0", null: false
    t.boolean "is_paid", default: false, null: false
    t.boolean "is_full_trip", default: false, null: false
    t.boolean "reserved_all_week", default: false, null: false
    t.datetime "deposit_policy_acknowledged_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "bed_id"
    t.decimal "cost_adjustment", precision: 10, scale: 2, default: "0.0", null: false
    t.string "adjustment_note"
    t.index ["bed_id"], name: "index_golfer_trips_on_bed_id"
    t.index ["golfer_id", "trip_id"], name: "index_golfer_trips_on_golfer_id_and_trip_id", unique: true
    t.index ["golfer_id"], name: "index_golfer_trips_on_golfer_id"
    t.index ["trip_id"], name: "index_golfer_trips_on_trip_id"
  end

  create_table "golfers", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "club_id", null: false
    t.integer "role", default: 0, null: false
    t.string "nickname"
    t.string "t_shirt_size"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "walkthrough_seen_at"
    t.index ["account_id", "club_id"], name: "index_golfers_on_account_id_and_club_id", unique: true
    t.index ["account_id"], name: "index_golfers_on_account_id"
    t.index ["club_id"], name: "index_golfers_on_club_id"
  end

  create_table "houses", force: :cascade do |t|
    t.bigint "trip_id", null: false
    t.string "name", null: false
    t.string "address"
    t.string "url"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["trip_id"], name: "index_houses_on_trip_id"
  end

  create_table "nights", force: :cascade do |t|
    t.bigint "trip_id", null: false
    t.date "stay_on"
    t.decimal "cost", precision: 10, scale: 2, default: "0.0", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["trip_id"], name: "index_nights_on_trip_id"
  end

  create_table "payments", force: :cascade do |t|
    t.bigint "golfer_trip_id", null: false
    t.decimal "amount", precision: 10, scale: 2, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "stripe_checkout_session_id"
    t.index ["golfer_trip_id"], name: "index_payments_on_golfer_trip_id"
    t.index ["stripe_checkout_session_id"], name: "index_payments_on_stripe_checkout_session_id", unique: true, where: "(stripe_checkout_session_id IS NOT NULL)"
  end

  create_table "rounds", force: :cascade do |t|
    t.bigint "trip_id", null: false
    t.bigint "course_id"
    t.date "plays_on"
    t.decimal "cost", precision: 10, scale: 2, default: "0.0", null: false
    t.string "tee_time"
    t.boolean "is_tournament_round", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "a_la_carte", default: false, null: false
    t.index ["course_id"], name: "index_rounds_on_course_id"
    t.index ["trip_id"], name: "index_rounds_on_trip_id"
  end

  create_table "solid_queue_batch_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "batch_id", null: false
    t.datetime "created_at", null: false
    t.index ["batch_id"], name: "index_solid_queue_batch_executions_on_batch_id"
    t.index ["job_id"], name: "index_solid_queue_batch_executions_on_job_id", unique: true
  end

  create_table "solid_queue_batches", force: :cascade do |t|
    t.string "active_job_batch_id"
    t.string "description"
    t.text "on_finish"
    t.text "on_success"
    t.text "on_failure"
    t.text "metadata"
    t.integer "total_jobs", default: 0, null: false
    t.integer "completed_jobs", default: 0, null: false
    t.integer "failed_jobs", default: 0, null: false
    t.datetime "enqueued_at"
    t.datetime "finished_at"
    t.datetime "failed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active_job_batch_id"], name: "index_solid_queue_batches_on_active_job_batch_id", unique: true
    t.index ["finished_at"], name: "index_solid_queue_batches_on_finished_at"
  end

  create_table "solid_queue_blocked_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.string "concurrency_key", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.index ["concurrency_key", "priority", "job_id"], name: "index_solid_queue_blocked_executions_for_release"
    t.index ["expires_at", "concurrency_key"], name: "index_solid_queue_blocked_executions_for_maintenance"
    t.index ["job_id"], name: "index_solid_queue_blocked_executions_on_job_id", unique: true
  end

  create_table "solid_queue_claimed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "process_id"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_claimed_executions_on_job_id", unique: true
    t.index ["process_id", "job_id"], name: "index_solid_queue_claimed_executions_on_process_id_and_job_id"
  end

  create_table "solid_queue_failed_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.text "error"
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_failed_executions_on_job_id", unique: true
  end

  create_table "solid_queue_jobs", force: :cascade do |t|
    t.string "queue_name", null: false
    t.string "class_name", null: false
    t.text "arguments"
    t.integer "priority", default: 0, null: false
    t.string "active_job_id"
    t.datetime "scheduled_at"
    t.datetime "finished_at"
    t.string "concurrency_key"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "batch_id"
    t.index ["active_job_id"], name: "index_solid_queue_jobs_on_active_job_id"
    t.index ["batch_id"], name: "index_solid_queue_jobs_on_batch_id"
    t.index ["class_name"], name: "index_solid_queue_jobs_on_class_name"
    t.index ["finished_at"], name: "index_solid_queue_jobs_on_finished_at"
    t.index ["queue_name", "finished_at"], name: "index_solid_queue_jobs_for_filtering"
    t.index ["scheduled_at", "finished_at"], name: "index_solid_queue_jobs_for_alerting"
  end

  create_table "solid_queue_pauses", force: :cascade do |t|
    t.string "queue_name", null: false
    t.datetime "created_at", null: false
    t.index ["queue_name"], name: "index_solid_queue_pauses_on_queue_name", unique: true
  end

  create_table "solid_queue_processes", force: :cascade do |t|
    t.string "kind", null: false
    t.datetime "last_heartbeat_at", null: false
    t.bigint "supervisor_id"
    t.integer "pid", null: false
    t.string "hostname"
    t.text "metadata"
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.index ["last_heartbeat_at"], name: "index_solid_queue_processes_on_last_heartbeat_at"
    t.index ["name", "supervisor_id"], name: "index_solid_queue_processes_on_name_and_supervisor_id", unique: true
    t.index ["supervisor_id"], name: "index_solid_queue_processes_on_supervisor_id"
  end

  create_table "solid_queue_ready_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_ready_executions_on_job_id", unique: true
    t.index ["priority", "job_id"], name: "index_solid_queue_poll_all"
    t.index ["queue_name", "priority", "job_id"], name: "index_solid_queue_poll_by_queue"
  end

  create_table "solid_queue_recurring_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "task_key", null: false
    t.datetime "run_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_recurring_executions_on_job_id", unique: true
    t.index ["task_key", "run_at"], name: "index_solid_queue_recurring_executions_on_task_key_and_run_at", unique: true
  end

  create_table "solid_queue_recurring_tasks", force: :cascade do |t|
    t.string "key", null: false
    t.string "schedule", null: false
    t.string "command", limit: 2048
    t.string "class_name"
    t.text "arguments"
    t.string "queue_name"
    t.integer "priority", default: 0
    t.boolean "static", default: true, null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_solid_queue_recurring_tasks_on_key", unique: true
    t.index ["static"], name: "index_solid_queue_recurring_tasks_on_static"
  end

  create_table "solid_queue_scheduled_executions", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "queue_name", null: false
    t.integer "priority", default: 0, null: false
    t.datetime "scheduled_at", null: false
    t.datetime "created_at", null: false
    t.index ["job_id"], name: "index_solid_queue_scheduled_executions_on_job_id", unique: true
    t.index ["scheduled_at", "priority", "job_id"], name: "index_solid_queue_dispatch_all"
  end

  create_table "solid_queue_semaphores", force: :cascade do |t|
    t.string "key", null: false
    t.integer "value", default: 1, null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_solid_queue_semaphores_on_expires_at"
    t.index ["key", "value"], name: "index_solid_queue_semaphores_on_key_and_value"
    t.index ["key"], name: "index_solid_queue_semaphores_on_key", unique: true
  end

  create_table "tournament_assignments", force: :cascade do |t|
    t.bigint "trip_id", null: false
    t.bigint "golfer_id", null: false
    t.bigint "round_id", null: false
    t.string "team", null: false
    t.integer "matchup_group", null: false
    t.string "match_type"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["golfer_id", "trip_id", "round_id"], name: "index_tournament_assignments_uniqueness", unique: true
    t.index ["golfer_id"], name: "index_tournament_assignments_on_golfer_id"
    t.index ["round_id"], name: "index_tournament_assignments_on_round_id"
    t.index ["trip_id"], name: "index_tournament_assignments_on_trip_id"
  end

  create_table "tournament_matchup_results", force: :cascade do |t|
    t.bigint "round_id", null: false
    t.integer "matchup_group", null: false
    t.string "result", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["round_id", "matchup_group"], name: "index_matchup_results_uniqueness", unique: true
    t.index ["round_id"], name: "index_tournament_matchup_results_on_round_id"
  end

  create_table "trip_financial_summaries", force: :cascade do |t|
    t.bigint "trip_id", null: false
    t.decimal "total_revenue", precision: 10, scale: 2, default: "0.0", null: false
    t.decimal "total_expenses", precision: 10, scale: 2, default: "0.0", null: false
    t.decimal "net", precision: 10, scale: 2, default: "0.0", null: false
    t.integer "committee_count", default: 0, null: false
    t.integer "man_nights", default: 0, null: false
    t.integer "registered_count", default: 0, null: false
    t.integer "attendee_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["trip_id"], name: "index_trip_financial_summaries_on_trip_id", unique: true
  end

  create_table "trip_photos", force: :cascade do |t|
    t.bigint "trip_id", null: false
    t.bigint "golfer_id", null: false
    t.string "caption"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["golfer_id"], name: "index_trip_photos_on_golfer_id"
    t.index ["trip_id"], name: "index_trip_photos_on_trip_id"
  end

  create_table "trip_unlocks", force: :cascade do |t|
    t.bigint "trip_id", null: false
    t.string "feature", null: false
    t.datetime "purchased_at"
    t.integer "price_cents"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "purchased_by_id"
    t.boolean "comped", default: false, null: false
    t.string "stripe_checkout_session_id"
    t.index ["purchased_by_id"], name: "index_trip_unlocks_on_purchased_by_id"
    t.index ["trip_id", "feature"], name: "index_trip_unlocks_on_trip_id_and_feature", unique: true
    t.index ["trip_id"], name: "index_trip_unlocks_on_trip_id"
  end

  create_table "trips", force: :cascade do |t|
    t.bigint "club_id", null: false
    t.string "name", null: false
    t.date "starts_on"
    t.boolean "completed", default: false, null: false
    t.date "deposit_due_date"
    t.boolean "active", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "captain_a_id"
    t.bigint "captain_b_id"
    t.string "team_a_name"
    t.string "team_b_name"
    t.boolean "settled", default: false, null: false
    t.boolean "first_night_free", default: true, null: false
    t.bigint "treasurer_id"
    t.string "planning_format"
    t.string "even_split_basis"
    t.decimal "budget", precision: 10, scale: 2
    t.date "balance_due_date"
    t.index ["captain_a_id"], name: "index_trips_on_captain_a_id"
    t.index ["captain_b_id"], name: "index_trips_on_captain_b_id"
    t.index ["club_id", "active"], name: "index_trips_on_club_id_and_active"
    t.index ["club_id"], name: "index_trips_on_club_id"
    t.index ["treasurer_id"], name: "index_trips_on_treasurer_id"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "bed_alert_opt_outs", "golfers"
  add_foreign_key "bed_alert_opt_outs", "trips"
  add_foreign_key "bedrooms", "houses"
  add_foreign_key "beds", "bedrooms"
  add_foreign_key "club_unlocks", "clubs"
  add_foreign_key "club_unlocks", "golfers", column: "purchased_by_id", on_delete: :nullify
  add_foreign_key "clubs", "golfers", column: "treasurer_id", on_delete: :nullify
  add_foreign_key "courses", "clubs"
  add_foreign_key "expenses", "golfers"
  add_foreign_key "expenses", "trips"
  add_foreign_key "golfer_nights", "golfers"
  add_foreign_key "golfer_nights", "nights"
  add_foreign_key "golfer_rounds", "golfers"
  add_foreign_key "golfer_rounds", "rounds"
  add_foreign_key "golfer_trips", "beds"
  add_foreign_key "golfer_trips", "golfers"
  add_foreign_key "golfer_trips", "trips"
  add_foreign_key "golfers", "accounts"
  add_foreign_key "golfers", "clubs"
  add_foreign_key "houses", "trips"
  add_foreign_key "nights", "trips"
  add_foreign_key "payments", "golfer_trips"
  add_foreign_key "rounds", "courses"
  add_foreign_key "rounds", "trips"
  add_foreign_key "solid_queue_batch_executions", "solid_queue_batches", column: "batch_id", on_delete: :cascade
  add_foreign_key "solid_queue_batch_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_blocked_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_claimed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_failed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_ready_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_recurring_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_scheduled_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "tournament_assignments", "golfers"
  add_foreign_key "tournament_assignments", "rounds"
  add_foreign_key "tournament_assignments", "trips"
  add_foreign_key "tournament_matchup_results", "rounds"
  add_foreign_key "trip_financial_summaries", "trips"
  add_foreign_key "trip_photos", "golfers"
  add_foreign_key "trip_photos", "trips"
  add_foreign_key "trip_unlocks", "golfers", column: "purchased_by_id", on_delete: :nullify
  add_foreign_key "trip_unlocks", "trips"
  add_foreign_key "trips", "clubs"
  add_foreign_key "trips", "golfers", column: "captain_a_id", on_delete: :nullify
  add_foreign_key "trips", "golfers", column: "captain_b_id", on_delete: :nullify
  add_foreign_key "trips", "golfers", column: "treasurer_id", on_delete: :nullify
end
