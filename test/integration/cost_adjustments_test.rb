require "test_helper"

class CostAdjustmentsTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "Club A")
    @owner_acct = Account.create!(first_name: "Owner", email: "owner@example.com", password: @pw)
    @owner = Golfer.create!(account: @owner_acct, club: @club, role: :owner)
    @member_acct = Account.create!(first_name: "Member", email: "member@example.com", password: @pw)
    @member = Golfer.create!(account: @member_acct, club: @club, role: :default)
    @trip = @club.trips.create!(name: "2026")
    @trip.nights.create!(stay_on: Date.current - 1, cost: 100)
    @trip.activate!
    @gt = GolferTrip.create!(golfer: @member, trip: @trip, cost: 500, balance: 500)
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "an owner applies a discount with a reason" do
    login(@owner_acct)
    patch adjust_club_golfer_trip_path(@club, @gt), params: { cost_adjustment: -100, adjustment_note: "goodwill" }
    @gt.reload
    assert_equal 400, @gt.cost
    assert_equal(-100, @gt.cost_adjustment)
    assert_equal "goodwill", @gt.adjustment_note
  end

  test "an out-of-bounds adjustment is rejected and leaves the cost unchanged" do
    login(@owner_acct)
    patch adjust_club_golfer_trip_path(@club, @gt), params: { cost_adjustment: -600, adjustment_note: "too much" }
    assert_equal 500, @gt.reload.cost
  end

  test "a finalized trip cannot be adjusted" do
    @trip.settle!
    login(@owner_acct)
    patch adjust_club_golfer_trip_path(@club, @gt), params: { cost_adjustment: -50, adjustment_note: "late" }
    assert_equal 500, @gt.reload.cost
  end

  test "a default golfer cannot adjust costs" do
    login(@member_acct)
    patch adjust_club_golfer_trip_path(@club, @gt), params: { cost_adjustment: -100, adjustment_note: "self discount" }
    assert_equal 500, @gt.reload.cost
  end

  test "an admin of another club cannot adjust this club's reservation" do
    other_acct = Account.create!(first_name: "X", email: "x@example.com", password: @pw)
    other_club = Club.create!(name: "Club B")
    Golfer.create!(account: other_acct, club: other_club, role: :owner)
    login(other_acct)

    patch adjust_club_golfer_trip_path(@club, @gt), params: { cost_adjustment: -50, adjustment_note: "x" }
    assert_response :not_found
    assert_equal 500, @gt.reload.cost
  end
end
