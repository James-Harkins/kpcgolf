require "test_helper"

class TripTest < ActiveSupport::TestCase
  setup do
    @club = Club.create!(name: "Club A")
    @trip = @club.trips.create!(name: "2026")
  end

  test "ends_on is the latest night or round date" do
    assert_nil @trip.ends_on
    @trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    @trip.rounds.create!(plays_on: Date.new(2026, 6, 3), cost: 120)
    assert_equal Date.new(2026, 6, 3), @trip.ends_on
  end

  test "checkout_date is the morning after the last night, or a later round" do
    @trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    @trip.nights.create!(stay_on: Date.new(2026, 6, 3), cost: 100)
    assert_equal Date.new(2026, 6, 4), @trip.checkout_date

    @trip.rounds.create!(plays_on: Date.new(2026, 6, 5), cost: 120)
    assert_equal Date.new(2026, 6, 5), @trip.checkout_date
  end

  test "start_date is the earliest of the trip start, nights, and rounds" do
    @trip.update!(starts_on: Date.new(2026, 6, 2))
    @trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    assert_equal Date.new(2026, 6, 1), @trip.start_date
  end

  test "full_trip_default_bookings? counts only whole-trip default golfers" do
    default = make_golfer("d", :default)
    admin = make_golfer("a", :admin)
    assert_not @trip.full_trip_default_bookings?

    GolferTrip.create!(golfer: admin, trip: @trip, cost: 0, balance: 0, is_full_trip: true)
    assert_not @trip.full_trip_default_bookings?, "an admin booking does not count"

    gt = GolferTrip.create!(golfer: default, trip: @trip, cost: 100, balance: 100, is_full_trip: false)
    assert_not @trip.full_trip_default_bookings?, "a partial default booking does not count"

    gt.update!(is_full_trip: true)
    assert @trip.full_trip_default_bookings?
  end

  def make_golfer(handle, role)
    Golfer.create!(account: Account.create!(first_name: handle, email: "#{handle}@c.test", password: "longenoughpass1"),
                   club: @club, role: role)
  end

  test "completable? requires the trip to be over, finalized, and not already complete" do
    @trip.nights.create!(stay_on: Date.current + 2, cost: 100)
    assert_not @trip.completable?, "not completable before the end date"

    @trip.nights.update_all(stay_on: Date.current)
    assert_not @trip.completable?, "not completable until the books are finalized"

    @trip.settle!
    assert @trip.completable?, "completable once over and finalized"

    @trip.update!(completed: true)
    assert_not @trip.completable?, "not completable once already complete"
  end

  test "completable? is false with no itinerary" do
    assert_not @trip.completable?
  end

  test "ended? and finalizable? track the end date and the finalized state" do
    assert_not @trip.ended?
    assert_not @trip.finalizable?
    @trip.nights.create!(stay_on: Date.current - 1, cost: 100)
    assert @trip.ended?
    assert @trip.finalizable?, "finalizable once the trip is over and not yet finalized"
    @trip.settle!
    assert_not @trip.finalizable?, "not finalizable once finalized"
  end

  test "openable? needs both a round and a night" do
    assert_not @trip.openable?
    @trip.rounds.create!(plays_on: Date.new(2026, 6, 1), cost: 120)
    assert_not @trip.openable?, "a round alone isn't enough"
    @trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    assert @trip.openable?
  end

  test "cost_format_configured? is true for kpc and manual once the trip exists" do
    assert @club.trips.create!(name: "KPC", planning_format: :kpc).cost_format_configured?
    assert @club.trips.create!(name: "Manual", planning_format: :manual).cost_format_configured?
  end

  test "cost_format_configured? requires a basis for even_split and a budget on the budget basis" do
    trip = @club.trips.create!(name: "Commie", planning_format: :even_split)
    assert_not trip.cost_format_configured?, "no basis chosen yet"

    trip.update!(even_split_basis: :budget, budget: nil)
    assert_not trip.cost_format_configured?, "budget basis still needs a budget"

    trip.update!(budget: 12_000)
    assert trip.cost_format_configured?

    trip.update!(even_split_basis: :live, budget: nil)
    assert trip.cost_format_configured?, "live basis needs no budget"
  end
end
