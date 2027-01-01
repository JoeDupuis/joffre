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

ActiveRecord::Schema[8.1].define(version: 2027_01_01_200000) do
  create_table "android_testers", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "email_address", null: false
    t.datetime "added_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "asked_at"
    t.index ["user_id"], name: "index_android_testers_on_user_id", unique: true
  end

  create_table "bids", force: :cascade do |t|
    t.integer "amount"
    t.datetime "created_at", null: false
    t.integer "game_id", null: false
    t.integer "player_id", null: false
    t.datetime "updated_at", null: false
    t.index ["game_id"], name: "index_bids_on_game_id"
    t.index ["player_id"], name: "index_bids_on_player_id"
  end

  create_table "cards", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "game_id", null: false
    t.integer "player_id", null: false
    t.integer "rank", null: false
    t.integer "score_modifier", default: 0, null: false
    t.integer "suite", null: false
    t.integer "trick_id"
    t.integer "trick_sequence"
    t.datetime "updated_at", null: false
    t.index ["game_id", "suite", "rank"], name: "index_cards_on_game_id_and_suite_and_rank", unique: true
    t.index ["game_id"], name: "index_cards_on_game_id"
    t.index ["player_id"], name: "index_cards_on_player_id"
    t.index ["trick_id", "trick_sequence"], name: "index_cards_on_trick_id_and_trick_sequence", unique: true
    t.index ["trick_id"], name: "index_cards_on_trick_id"
  end

  create_table "comment_replies", force: :cascade do |t|
    t.integer "error_report_id", null: false
    t.integer "user_id", null: false
    t.integer "author_id", null: false
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["author_id"], name: "index_comment_replies_on_author_id"
    t.index ["error_report_id"], name: "index_comment_replies_on_error_report_id"
    t.index ["user_id"], name: "index_comment_replies_on_user_id"
  end

  create_table "daily_totals", force: :cascade do |t|
    t.date "date", null: false
    t.json "counts", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["date"], name: "index_daily_totals_on_date", unique: true
  end

  create_table "error_events", force: :cascade do |t|
    t.integer "error_report_id", null: false
    t.integer "user_id"
    t.integer "game_id"
    t.text "message"
    t.text "backtrace"
    t.string "page"
    t.string "user_agent"
    t.string "screen"
    t.string "release"
    t.string "request_id"
    t.json "steps", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "screen_code"
    t.index ["error_report_id"], name: "index_error_events_on_error_report_id"
    t.index ["game_id"], name: "index_error_events_on_game_id"
    t.index ["request_id"], name: "index_error_events_on_request_id"
    t.index ["user_id"], name: "index_error_events_on_user_id"
  end

  create_table "error_reports", force: :cascade do |t|
    t.string "fingerprint", null: false
    t.string "error_class", null: false
    t.text "message"
    t.text "backtrace"
    t.string "source"
    t.integer "occurrences", default: 0, null: false
    t.datetime "last_occurred_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "kind", default: 0, null: false
    t.datetime "alerted_at"
    t.datetime "acknowledged_at"
    t.index ["fingerprint"], name: "index_error_reports_on_fingerprint", unique: true
  end

  create_table "feature_groups", force: :cascade do |t|
    t.integer "feature_id", null: false
    t.integer "group_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["feature_id", "group_id"], name: "index_feature_groups_on_feature_id_and_group_id", unique: true
    t.index ["group_id"], name: "index_feature_groups_on_group_id"
  end

  create_table "feature_memberships", force: :cascade do |t|
    t.integer "feature_id", null: false
    t.integer "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["feature_id", "user_id"], name: "index_feature_memberships_on_feature_id_and_user_id", unique: true
    t.index ["user_id"], name: "index_feature_memberships_on_user_id"
  end

  create_table "features", force: :cascade do |t|
    t.string "name", null: false
    t.boolean "everyone", default: false, null: false
    t.date "ends_on"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_features_on_name", unique: true
  end

  create_table "friendships", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "friend_id", null: false
    t.boolean "pending", default: true, null: false
    t.datetime "updated_at", null: false
    t.integer "user_id", null: false
    t.index ["friend_id"], name: "index_friendships_on_friend_id"
    t.index ["pending"], name: "index_friendships_on_pending"
    t.index ["user_id", "friend_id"], name: "index_friendships_on_user_id_and_friend_id", unique: true
    t.index ["user_id"], name: "index_friendships_on_user_id"
  end

  create_table "games", force: :cascade do |t|
    t.integer "all_players_pass_strategy", default: 1, null: false
    t.datetime "created_at", null: false
    t.string "game_code"
    t.integer "max_score", default: 41, null: false
    t.integer "minimum_bid", default: 6, null: false
    t.string "name"
    t.integer "status", default: 0, null: false
    t.datetime "updated_at", null: false
    t.json "last_hand_trick"
    t.boolean "insult_penalty", default: false, null: false
    t.boolean "dealer_can_match", default: false, null: false
    t.boolean "bidder_wins_double_finish", default: false, null: false
    t.integer "rematch_id"
    t.integer "turn_limit", default: 0, null: false
    t.datetime "turn_ends_at"
    t.boolean "public", default: false, null: false
    t.datetime "starts_at"
    t.boolean "hide_last_trick", default: false, null: false
    t.datetime "turn_started_at"
    t.boolean "asked_for_stand_in", default: false, null: false
    t.index ["game_code"], name: "index_games_on_game_code", unique: true
    t.index ["public", "status"], name: "index_games_on_public_and_status"
    t.index ["rematch_id"], name: "index_games_on_rematch_id"
  end

  create_table "group_memberships", force: :cascade do |t|
    t.integer "group_id", null: false
    t.integer "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["group_id", "user_id"], name: "index_group_memberships_on_group_id_and_user_id", unique: true
    t.index ["user_id"], name: "index_group_memberships_on_user_id"
  end

  create_table "groups", force: :cascade do |t|
    t.string "name", null: false, collation: "NOCASE"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_groups_on_name", unique: true
  end

  create_table "invitations", force: :cascade do |t|
    t.integer "game_id", null: false
    t.integer "user_id", null: false
    t.integer "inviter_id", null: false
    t.integer "team", null: false
    t.integer "status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["game_id", "user_id"], name: "index_invitations_on_game_id_and_user_id", unique: true
    t.index ["inviter_id"], name: "index_invitations_on_inviter_id"
    t.index ["user_id"], name: "index_invitations_on_user_id"
  end

  create_table "line_readings", force: :cascade do |t|
    t.datetime "time", null: false
    t.float "typical_ms"
    t.float "worst_ms"
    t.integer "checks", null: false
    t.integer "lost", null: false
    t.index ["time"], name: "index_line_readings_on_time"
  end

  create_table "messages", force: :cascade do |t|
    t.integer "game_id", null: false
    t.integer "user_id", null: false
    t.string "body"
    t.string "phrase"
    t.integer "hand_number"
    t.string "token"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["game_id", "id"], name: "index_messages_on_game_id_and_id"
    t.index ["game_id", "user_id", "token"], name: "index_messages_on_game_id_and_user_id_and_token", unique: true
    t.index ["user_id"], name: "index_messages_on_user_id"
  end

  create_table "moves", force: :cascade do |t|
    t.integer "game_id", null: false
    t.integer "player_id"
    t.integer "number", null: false
    t.integer "kind", null: false
    t.json "state", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "by_bot", default: false, null: false
    t.index ["game_id", "number"], name: "index_moves_on_game_id_and_number", unique: true
    t.index ["player_id"], name: "index_moves_on_player_id"
  end

  create_table "passkeys", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "external_id", null: false
    t.string "public_key", null: false
    t.integer "sign_count", default: 0, null: false
    t.string "user_agent"
    t.datetime "last_used_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "host", null: false
    t.index ["external_id"], name: "index_passkeys_on_external_id", unique: true
    t.index ["user_id"], name: "index_passkeys_on_user_id"
  end

  create_table "photos", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "source", null: false
    t.binary "image"
    t.datetime "checked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_photos_on_user_id", unique: true
  end

  create_table "played_hands", force: :cascade do |t|
    t.integer "game_id"
    t.integer "number", null: false
    t.integer "status", default: 0, null: false
    t.integer "dealer", null: false
    t.json "rules", null: false
    t.json "scores", null: false
    t.json "deal", null: false
    t.integer "declarer"
    t.integer "contract"
    t.json "points"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "copied_at"
    t.index ["copied_at"], name: "index_played_hands_on_copied_at"
    t.index ["game_id"], name: "index_played_hands_on_game_id"
    t.index ["updated_at"], name: "index_played_hands_on_updated_at"
  end

  create_table "played_moves", force: :cascade do |t|
    t.integer "played_hand_id", null: false
    t.integer "user_id"
    t.integer "number", null: false
    t.integer "seat", null: false
    t.integer "kind", null: false
    t.integer "value"
    t.integer "actor", null: false
    t.integer "bot_version"
    t.datetime "created_at", null: false
    t.string "bot_level"
    t.string "bot_style"
    t.index ["created_at"], name: "index_played_moves_on_created_at"
    t.index ["played_hand_id", "number"], name: "index_played_moves_on_played_hand_id_and_number", unique: true
    t.index ["user_id"], name: "index_played_moves_on_user_id"
  end

  create_table "player_reports", force: :cascade do |t|
    t.integer "reporter_id"
    t.integer "reported_id"
    t.integer "game_id"
    t.string "reporter_name", null: false
    t.string "reported_name", null: false
    t.integer "reason", null: false
    t.text "details"
    t.json "messages", default: [], null: false
    t.datetime "handled_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["game_id"], name: "index_player_reports_on_game_id"
    t.index ["reported_id"], name: "index_player_reports_on_reported_id"
    t.index ["reporter_id"], name: "index_player_reports_on_reporter_id"
  end

  create_table "players", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.boolean "dealer", default: false, null: false
    t.integer "game_id", null: false
    t.integer "order"
    t.boolean "owner", default: false, null: false
    t.integer "team"
    t.datetime "updated_at", null: false
    t.integer "user_id", null: false
    t.boolean "voted_to_end", default: false, null: false
    t.integer "seen_move", default: 0, null: false
    t.datetime "last_seen_at"
    t.boolean "hidden", default: false, null: false
    t.integer "cleared_move", default: 0, null: false
    t.integer "read_message", default: 0, null: false
    t.integer "missed_turns", default: 0, null: false
    t.integer "bots_answer"
    t.datetime "waiting_at"
    t.boolean "voted_for_stand_in", default: false, null: false
    t.index ["game_id", "user_id"], name: "index_players_on_game_id_and_user_id", unique: true
    t.index ["game_id"], name: "index_players_on_game_id"
    t.index ["user_id"], name: "index_players_on_user_id"
  end

  create_table "push_subscriptions", force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "session_id"
    t.string "endpoint", null: false
    t.string "p256dh_key"
    t.string "auth_key"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "locale"
    t.index ["endpoint"], name: "index_push_subscriptions_on_endpoint", unique: true
    t.index ["session_id"], name: "index_push_subscriptions_on_session_id"
    t.index ["user_id"], name: "index_push_subscriptions_on_user_id"
  end

  create_table "round_scores", force: :cascade do |t|
    t.integer "bid_amount"
    t.integer "bidder_id"
    t.datetime "created_at", null: false
    t.integer "game_id", null: false
    t.integer "number", null: false
    t.integer "points_taken"
    t.integer "score", null: false
    t.integer "team", null: false
    t.datetime "updated_at", null: false
    t.index ["bidder_id"], name: "index_round_scores_on_bidder_id"
    t.index ["game_id", "number", "team"], name: "index_round_scores_on_game_id_and_number_and_team", unique: true
    t.index ["game_id"], name: "index_round_scores_on_game_id"
  end

  create_table "screenshots", force: :cascade do |t|
    t.integer "error_event_id", null: false
    t.integer "user_id", null: false
    t.binary "image", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["error_event_id"], name: "index_screenshots_on_error_event_id", unique: true
    t.index ["user_id"], name: "index_screenshots_on_user_id"
  end

  create_table "server_readings", force: :cascade do |t|
    t.datetime "time", null: false
    t.float "cpu"
    t.float "memory"
    t.float "drive_wait_ms"
    t.float "drive_stuck_ms"
    t.float "drive_full"
    t.json "counters", default: {}, null: false
    t.index ["time"], name: "index_server_readings_on_time", unique: true
  end

  create_table "sessions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "ip_address"
    t.datetime "updated_at", null: false
    t.string "user_agent"
    t.integer "user_id", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "sign_in_links", force: :cascade do |t|
    t.integer "user_id"
    t.string "token_digest", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "email_address"
    t.string "return_to"
    t.string "code_digest"
    t.integer "code_attempts", default: 0, null: false
    t.index ["email_address"], name: "index_sign_in_links_on_email_address"
    t.index ["token_digest"], name: "index_sign_in_links_on_token_digest", unique: true
    t.index ["user_id"], name: "index_sign_in_links_on_user_id"
  end

  create_table "silences", force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "other_id", null: false
    t.boolean "blocked", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["other_id"], name: "index_silences_on_other_id"
    t.index ["user_id", "other_id"], name: "index_silences_on_user_id_and_other_id", unique: true
  end

  create_table "tricks", force: :cascade do |t|
    t.boolean "completed", default: false, null: false
    t.datetime "created_at", null: false
    t.integer "game_id", null: false
    t.integer "sequence", null: false
    t.datetime "updated_at", null: false
    t.integer "value"
    t.integer "winner_id"
    t.integer "insulted_team"
    t.index ["game_id", "sequence"], name: "index_tricks_on_game_id_and_sequence", unique: true
    t.index ["game_id"], name: "index_tricks_on_game_id"
    t.index ["winner_id"], name: "index_tricks_on_winner_id"
  end

  create_table "trip_slots", force: :cascade do |t|
    t.datetime "time", null: false
    t.json "buckets", default: {}, null: false
    t.index ["time"], name: "index_trip_slots_on_time", unique: true
  end

  create_table "trips", force: :cascade do |t|
    t.string "request_id", null: false
    t.datetime "time", null: false
    t.string "turbo"
    t.boolean "redirect", default: false, null: false
    t.boolean "counted", default: false, null: false
    t.json "server", default: {}, null: false
    t.index ["request_id"], name: "index_trips_on_request_id", unique: true
    t.index ["time"], name: "index_trips_on_time"
    t.index ["turbo"], name: "index_trips_on_turbo"
  end

  create_table "users", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "email_address", null: false
    t.string "locale"
    t.string "name", null: false
    t.string "password_digest"
    t.datetime "updated_at", null: false
    t.string "user_code"
    t.datetime "last_active_at"
    t.boolean "admin", default: false, null: false
    t.boolean "bot", default: false, null: false
    t.string "passkey_handle"
    t.string "photo_key"
    t.string "error_key_digest"
    t.boolean "hide_bad_words", default: true, null: false
    t.datetime "suspended_at"
    t.datetime "android_app_opened_at"
    t.string "friend_link_token"
    t.datetime "early_notice_closed_at"
    t.datetime "last_here_at"
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
    t.index ["error_key_digest"], name: "index_users_on_error_key_digest", unique: true
    t.index ["friend_link_token"], name: "index_users_on_friend_link_token", unique: true
    t.index ["passkey_handle"], name: "index_users_on_passkey_handle", unique: true
    t.index ["photo_key"], name: "index_users_on_photo_key", unique: true
    t.index ["user_code"], name: "index_users_on_user_code", unique: true
  end

  add_foreign_key "android_testers", "users", on_delete: :cascade
  add_foreign_key "bids", "games"
  add_foreign_key "bids", "players"
  add_foreign_key "cards", "games"
  add_foreign_key "cards", "players"
  add_foreign_key "cards", "tricks"
  add_foreign_key "comment_replies", "error_reports", on_delete: :cascade
  add_foreign_key "comment_replies", "users", column: "author_id", on_delete: :cascade
  add_foreign_key "comment_replies", "users", on_delete: :cascade
  add_foreign_key "error_events", "error_reports", on_delete: :cascade
  add_foreign_key "error_events", "games", on_delete: :nullify
  add_foreign_key "error_events", "users", on_delete: :nullify
  add_foreign_key "feature_groups", "features", on_delete: :cascade
  add_foreign_key "feature_groups", "groups", on_delete: :cascade
  add_foreign_key "feature_memberships", "features", on_delete: :cascade
  add_foreign_key "feature_memberships", "users", on_delete: :cascade
  add_foreign_key "friendships", "users"
  add_foreign_key "friendships", "users", column: "friend_id"
  add_foreign_key "games", "games", column: "rematch_id", on_delete: :nullify
  add_foreign_key "group_memberships", "groups", on_delete: :cascade
  add_foreign_key "group_memberships", "users", on_delete: :cascade
  add_foreign_key "invitations", "games"
  add_foreign_key "invitations", "users"
  add_foreign_key "invitations", "users", column: "inviter_id"
  add_foreign_key "messages", "games"
  add_foreign_key "messages", "users"
  add_foreign_key "moves", "games"
  add_foreign_key "moves", "players"
  add_foreign_key "passkeys", "users"
  add_foreign_key "photos", "users"
  add_foreign_key "played_hands", "games", on_delete: :nullify
  add_foreign_key "played_moves", "played_hands", on_delete: :cascade
  add_foreign_key "played_moves", "users", on_delete: :nullify
  add_foreign_key "player_reports", "games", on_delete: :nullify
  add_foreign_key "player_reports", "users", column: "reported_id", on_delete: :nullify
  add_foreign_key "player_reports", "users", column: "reporter_id", on_delete: :nullify
  add_foreign_key "players", "games"
  add_foreign_key "players", "users"
  add_foreign_key "push_subscriptions", "sessions", on_delete: :cascade
  add_foreign_key "push_subscriptions", "users"
  add_foreign_key "round_scores", "games"
  add_foreign_key "round_scores", "players", column: "bidder_id"
  add_foreign_key "screenshots", "error_events", on_delete: :cascade
  add_foreign_key "screenshots", "users", on_delete: :cascade
  add_foreign_key "sessions", "users"
  add_foreign_key "sign_in_links", "users"
  add_foreign_key "silences", "users", column: "other_id", on_delete: :cascade
  add_foreign_key "silences", "users", on_delete: :cascade
  add_foreign_key "tricks", "games"
  add_foreign_key "tricks", "players", column: "winner_id"
end
