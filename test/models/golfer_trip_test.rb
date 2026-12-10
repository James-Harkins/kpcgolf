require "test_helper"

class GolferTripTest < ActiveSupport::TestCase
  setup do
    @club = Club.create!(name: "Club A")
    acct = Account.create!(first_name: "Soldier", email: "s@example.com", password: "longenoughpass1")
    @golfer = Golfer.create!(account: acct, club: @club, role: :default)
    @trip = @club.trips.create!(name: "2026")
    @gt = GolferTrip.create!(golfer: @golfer, trip: @trip, cost: 500, balance: 500)
  end

  test "a discount lowers the cost and recomputes the balance" do
    assert @gt.adjust_cost(adjustment: -100, note: "goodwill")
    assert_equal 400, @gt.cost
    assert_equal(-100, @gt.cost_adjustment)
    assert_equal 500, @gt.base_cost
    assert_equal 400, @gt.balance
    assert @gt.adjusted?
  end

  test "a surcharge raises the cost" do
    assert @gt.adjust_cost(adjustment: 75, note: "single room")
    assert_equal 575, @gt.cost
    assert_equal 500, @gt.base_cost
  end

  test "re-adjusting keeps the base cost stable" do
    @gt.adjust_cost(adjustment: -100, note: "goodwill")
    @gt.adjust_cost(adjustment: -250, note: "bigger discount")
    assert_equal 500, @gt.base_cost
    assert_equal 250, @gt.cost
  end

  test "clearing the adjustment restores the base cost and drops the note" do
    @gt.adjust_cost(adjustment: -100, note: "goodwill")
    assert @gt.adjust_cost(adjustment: 0, note: "")
    assert_equal 500, @gt.cost
    assert_not @gt.adjusted?
    assert_nil @gt.adjustment_note
  end

  test "a discount cannot push the net cost below zero" do
    assert_not @gt.adjust_cost(adjustment: -600, note: "too much")
    assert @gt.errors[:cost].any?
    assert_equal 500, @gt.reload.cost
  end

  test "the adjustment magnitude is capped at the maximum" do
    assert_not @gt.adjust_cost(adjustment: -2001, note: "typo"), "over the cap is rejected"
    assert_not @gt.adjust_cost(adjustment: 2001, note: "typo"), "over the cap is rejected"
    assert @gt.adjust_cost(adjustment: 2000, note: "max surcharge"), "exactly the cap is allowed"
    assert_equal 2500, @gt.cost
  end

  test "manual trips allow a far higher cost cap than KPC trips" do
    manual_trip = @club.trips.create!(name: "Manual", planning_format: :manual)
    gt = GolferTrip.create!(golfer: @golfer, trip: manual_trip, cost: 0, balance: 0)
    assert_not gt.adjust_cost(adjustment: 10_001, note: "over"), "over the manual cap is rejected"
    assert gt.adjust_cost(adjustment: 10_000, note: "max"), "exactly the manual cap is allowed"
    assert_equal 10_000, gt.cost
  end

  test "a non-zero adjustment requires a reason" do
    assert_not @gt.adjust_cost(adjustment: -50, note: "")
    assert_not @gt.adjust_cost(adjustment: -50, note: "   ")
    assert @gt.errors[:adjustment_note].any?
  end

  test "the adjustment recomputes balance against payments" do
    @gt.payments.create!(amount: 300)
    @gt.recompute_balance!
    @gt.adjust_cost(adjustment: -100, note: "goodwill")
    assert_equal 400, @gt.cost
    assert_equal 100, @gt.balance
  end
end
