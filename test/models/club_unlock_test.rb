require "test_helper"

class ClubUnlockTest < ActiveSupport::TestCase
  setup do
    @club = Club.create!(name: "North Jersey")
  end

  test "a club-level unlock is one-time per feature" do
    @club.club_unlocks.create!(feature: "history")
    dup = @club.club_unlocks.new(feature: "history")
    assert_not dup.valid?
    assert_includes dup.errors[:feature], "has already been taken"
  end

  test "rejects a feature that is not club-level" do
    unlock = @club.club_unlocks.new(feature: "beds")
    assert_not unlock.valid?
  end

  test "grant! records the charge and is idempotent on a retried webhook" do
    ClubUnlock.grant!(club: @club, features: %w[history], amount_cents: 2900, session_id: "cs_1")
    assert_equal 1, @club.club_unlocks.count
    ClubUnlock.grant!(club: @club, features: %w[history], amount_cents: 2900, session_id: "cs_1")
    assert_equal 1, @club.club_unlocks.count
    unlock = @club.club_unlocks.find_by(feature: "history")
    assert_equal 2900, unlock.price_cents
    assert_not unlock.comped
  end

  test "club unlocked? honors the monetization flag" do
    assert @club.unlocked?("history"), "free while monetization is off"
    ENV["MONETIZATION_ENABLED"] = "true"
    assert_not @club.unlocked?("history")
    @club.club_unlocks.create!(feature: "history")
    assert @club.reload.unlocked?("history")
  ensure
    ENV.delete("MONETIZATION_ENABLED")
  end
end
