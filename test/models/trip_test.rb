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

  test "completable? only after the end date and only while not complete" do
    @trip.nights.create!(stay_on: Date.current + 2, cost: 100)
    assert_not @trip.completable?, "not completable before the end date"

    @trip.nights.update_all(stay_on: Date.current)
    assert @trip.completable?, "completable once the end date has arrived"

    @trip.update!(completed: true)
    assert_not @trip.completable?, "not completable once already complete"
  end

  test "completable? is false with no itinerary" do
    assert_not @trip.completable?
  end
end
