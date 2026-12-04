require "test_helper"

# Parity tests for the business logic ported from ~/kpc, re-rooted on the club-scoped
# Golfer/Trip.
class PlannerLogicTest < ActiveSupport::TestCase
  setup do
    @club = Club.create!(name: "Crew")
    @trip = @club.trips.create!(name: "2026 Trip", deposit_due_date: Date.new(2026, 6, 1))
    @n1 = @trip.nights.create!(stay_on: Date.new(2026, 7, 1), cost: 100)
    @n2 = @trip.nights.create!(stay_on: Date.new(2026, 7, 2), cost: 100)
    @r1 = @trip.rounds.create!(cost: 120)
    @r2 = @trip.rounds.create!(cost: 120)
  end

  def make_golfer(role: :default, email: "g@example.com")
    acct = Account.create!(first_name: "G", email: email, password: "longenoughpass1")
    Golfer.create!(account: acct, club: @club, role: role)
  end

  def attend_all(golfer)
    golfer.golfer_nights.create!(night: @n1)
    golfer.golfer_nights.create!(night: @n2)
    golfer.golfer_rounds.create!(round: @r1)
    golfer.golfer_rounds.create!(round: @r2)
  end

  test "cost calc: gross is nights + rounds; full trip comps the first night" do
    golfer = make_golfer
    attend_all(golfer)
    gt = golfer.golfer_trips.create!(trip: @trip, is_full_trip: false)

    assert_equal 440, golfer.trip_gross_total_cost(@trip.id)
    assert_equal 440, golfer.trip_net_total_cost(@trip.id)

    gt.update!(is_full_trip: true)
    assert_equal 340, golfer.trip_net_total_cost(@trip.id), "first night (100) should be comped"
  end

  test "cost calc: an a-la-carte round adds nothing to the golfer's cost" do
    ala = @trip.rounds.create!(cost: 150, a_la_carte: true) # golfers pay the course directly
    golfer = make_golfer
    attend_all(golfer)
    golfer.golfer_rounds.create!(round: ala)
    golfer.golfer_trips.create!(trip: @trip, is_full_trip: false)

    # 2 nights (100) + 2 rounds (120) = 440; the a-la-carte round is not billed.
    assert_equal 440, golfer.trip_net_total_cost(@trip.id)
  end

  test "cost calc: no first-night comp when the incentive is off" do
    @trip.update!(first_night_free: false)
    golfer = make_golfer
    attend_all(golfer)
    golfer.golfer_trips.create!(trip: @trip, is_full_trip: true)

    assert_equal 440, golfer.trip_net_total_cost(@trip.id), "full trip pays every night when the incentive is off"
    assert_equal 2, @trip.total_man_nights, "both default nights count when the incentive is off"
  end

  test "deposit ledger: upward crossing, deadline tiers, and refund un-meets" do
    golfer = make_golfer
    gt = golfer.golfer_trips.create!(trip: @trip, cost: 340)
    assert_equal 170, gt.deposit_amount

    assert_nil gt.deposit_met_at
    assert_equal 3, gt.bed_priority_tier, "no deposit -> tier 3"

    on_time = gt.payments.create!(amount: 200, created_at: Time.utc(2026, 5, 1))
    assert_equal on_time.created_at.to_i, gt.deposit_met_at.to_i
    assert gt.deposit_met_by_deadline?
    assert_equal 1, gt.bed_priority_tier, "met by deadline -> tier 1"

    gt.payments.create!(amount: -100, created_at: Time.utc(2026, 5, 15)) # net 100 < 170
    assert_nil gt.deposit_met_at, "refund below threshold un-meets the deposit"
    assert_equal 3, gt.bed_priority_tier

    gt.payments.create!(amount: 100, created_at: Time.utc(2026, 7, 1)) # net 200, after deadline
    assert gt.deposit_met?
    assert_not gt.deposit_met_by_deadline?
    assert_equal 2, gt.bed_priority_tier, "met late -> tier 2"
  end

  test "owner/admin golfers are tier 0" do
    owner = make_golfer(role: :owner, email: "o@example.com")
    gt = owner.golfer_trips.create!(trip: @trip, cost: 340)
    assert_equal 0, gt.bed_priority_tier
  end

  test "recompute_balance floors at zero and toggles is_paid" do
    golfer = make_golfer
    gt = golfer.golfer_trips.create!(trip: @trip, cost: 340, balance: 340)

    gt.payments.create!(amount: 340)
    gt.recompute_balance!
    assert_equal 0, gt.balance
    assert gt.is_paid

    gt.payments.create!(amount: -40) # a refund
    gt.recompute_balance!
    assert_equal 40, gt.balance
    assert_not gt.is_paid

    gt.payments.create!(amount: 400) # overpay: net now 700 vs cost 340
    gt.recompute_balance!
    assert_equal 0, gt.balance, "balance never goes negative"
  end

  test "feature gating: unlocked while monetization is off; gated when on" do
    assert @trip.unlocked?("beds"), "everything is free while MONETIZATION_ENABLED is off"

    ENV["MONETIZATION_ENABLED"] = "true"
    begin
      assert_not @trip.unlocked?("beds")
      @trip.trip_unlocks.create!(feature: "beds")
      assert @trip.reload.unlocked?("beds")
    ensure
      ENV.delete("MONETIZATION_ENABLED")
    end
  end

  test "a club can run several active trips at once" do
    other = @club.trips.create!(name: "Second Trip")
    other.activate!
    @trip.activate!

    assert @trip.reload.active
    assert other.reload.active
    assert_includes @club.active_trips, @trip
    assert_includes @club.active_trips, other
  end

  test "a completed trip drops out of active_trips" do
    @trip.activate!
    assert_includes @club.active_trips, @trip
    @trip.update!(completed: true)
    assert_not_includes @club.active_trips, @trip
  end
end
