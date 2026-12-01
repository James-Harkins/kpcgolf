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

ActiveRecord::Schema[7.2].define(version: 2026_12_01_145653) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "plpgsql"

  create_table "accounts", force: :cascade do |t|
    t.string "email", null: false
    t.string "password_digest", null: false
    t.string "name", null: false
    t.string "reset_digest"
    t.datetime "reset_sent_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_accounts_on_email", unique: true
  end

  create_table "clubs", force: :cascade do |t|
    t.string "name", null: false
    t.string "slug", null: false
    t.string "invite_token", null: false
    t.string "treasurer_name"
    t.string "treasurer_venmo"
    t.string "treasurer_paypal"
    t.string "treasurer_email"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["invite_token"], name: "index_clubs_on_invite_token", unique: true
    t.index ["slug"], name: "index_clubs_on_slug", unique: true
  end

  create_table "golfers", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "club_id", null: false
    t.integer "role", default: 0, null: false
    t.string "nickname"
    t.string "t_shirt_size"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "club_id"], name: "index_golfers_on_account_id_and_club_id", unique: true
    t.index ["account_id"], name: "index_golfers_on_account_id"
    t.index ["club_id"], name: "index_golfers_on_club_id"
  end

  add_foreign_key "golfers", "accounts"
  add_foreign_key "golfers", "clubs"
end
