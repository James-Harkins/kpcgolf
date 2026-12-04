require "test_helper"

# Guards against a golfer being booked onto the same night or round twice. The
# unique indexes on the join tables are the backstop; the facade's find_or_create_by
# keeps a double submit idempotent instead of raising.
class GolferTripFacadeTest < ActiveSupport::TestCase
  setup do
    @club = Club.create!(name: "North Jersey")
    @golfer = Golfer.create!(account: Account.create!(first_name: "Chris", email: "chris@nj.test", password: "longenoughpass1"),
                             club: @club, role: :default)
    @trip = @club.trips.create!(name: "Myrtle 2026")
    @course = @club.courses.create!(name: "TPC", region: "Myrtle")
    @night = @trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    @round = @trip.rounds.create!(course: @course, plays_on: Date.new(2026, 6, 1), cost: 120)
  end

  test "building a whole-trip registration twice does not duplicate night or round joins" do
    2.times { GolferTripFacade.create_new_golfer_trip(@golfer, @trip, full_trip: "1") }
    assert_equal 1, @golfer.golfer_nights.where(night: @night).count
    assert_equal 1, @golfer.golfer_rounds.where(round: @round).count
  end

  test "building a subset registration twice does not duplicate joins" do
    params = { nights: [ @night.id ], rounds: [ @round.id ] }
    2.times { GolferTripFacade.create_new_golfer_trip(@golfer, @trip, params) }
    assert_equal 1, @golfer.golfer_nights.count
    assert_equal 1, @golfer.golfer_rounds.count
  end

  test "the database refuses a duplicate night booking" do
    @golfer.golfer_nights.create!(night: @night)
    assert_raises(ActiveRecord::RecordNotUnique) do
      GolferNight.connection.execute(
        "INSERT INTO golfer_nights (golfer_id, night_id, created_at, updated_at) " \
        "VALUES (#{@golfer.id}, #{@night.id}, NOW(), NOW())"
      )
    end
  end

  test "the database refuses a duplicate round booking" do
    @golfer.golfer_rounds.create!(round: @round)
    assert_raises(ActiveRecord::RecordNotUnique) do
      GolferRound.connection.execute(
        "INSERT INTO golfer_rounds (golfer_id, round_id, created_at, updated_at) " \
        "VALUES (#{@golfer.id}, #{@round.id}, NOW(), NOW())"
      )
    end
  end

  test "a golfer cannot hold two golfer_trips for the same trip" do
    GolferTrip.create!(golfer: @golfer, trip: @trip, cost: 100, balance: 100)
    dup = GolferTrip.new(golfer: @golfer, trip: @trip, cost: 100, balance: 100)
    assert_not dup.valid?
    assert_includes dup.errors[:golfer_id], "has already been taken"
  end
end
