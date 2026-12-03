require "test_helper"

class SettleTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "Club A")
    @owner_acct = Account.create!(first_name: "Owner", email: "owner@example.com", password: @pw)
    @owner = Golfer.create!(account: @owner_acct, club: @club, role: :owner)
    @admin_acct = Account.create!(first_name: "Admin", email: "admin@example.com", password: @pw)
    @admin = Golfer.create!(account: @admin_acct, club: @club, role: :admin)
    @member_acct = Account.create!(first_name: "Member", email: "member@example.com", password: @pw)
    @member = Golfer.create!(account: @member_acct, club: @club, role: :default)

    @trip = @club.trips.create!(name: "2026")
    # A past night/round so the trip is over (ended?) and its books can be finalized.
    @trip.nights.create!(stay_on: Date.current - 2, cost: 100)
    @trip.rounds.create!(plays_on: Date.current - 2, cost: 80)
    @trip.activate!
    @gt = GolferTrip.create!(golfer: @member, trip: @trip, cost: 300, balance: 300)
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "a trip cannot be completed until its expenses are finalized" do
    login(@owner_acct)
    patch complete_club_trip_path(@club, @trip)
    assert_not @trip.reload.completed?, "completion should be blocked until finalized"

    @trip.settle! # finalize the books
    patch complete_club_trip_path(@club, @trip)
    assert @trip.reload.completed?, "completion is allowed once finalized"
  end

  test "a trip cannot be finalized until it is over" do
    future = @club.trips.create!(name: "2099")
    future.nights.create!(stay_on: Date.current + 1.month, cost: 100)
    future.activate!
    login(@owner_acct)
    patch settle_club_trip_path(@club, future)
    assert_not future.reload.settled?, "finalizing should be blocked before the trip ends"
  end

  test "a settled trip blocks payments until unsettled" do
    login(@owner_acct)
    patch settle_club_trip_path(@club, @trip)
    assert @trip.reload.settled?

    assert_no_difference "Payment.count" do
      post club_golfer_trip_payments_path(@club, @gt), params: { amount: 50 }
    end

    patch unsettle_club_trip_path(@club, @trip)
    assert_not @trip.reload.settled?
    assert_difference "Payment.count", 1 do
      post club_golfer_trip_payments_path(@club, @gt), params: { amount: 50 }
    end
  end

  test "a settled trip blocks expense changes" do
    @trip.settle!
    login(@owner_acct)
    assert_no_difference "Expense.count" do
      post club_trip_expenses_path(@club, @trip), params: { expense: { description: "x", amount: 100, golfer_id: @owner.id } }
    end
  end

  test "a non-owner admin cannot settle or unsettle" do
    login(@admin_acct)
    patch settle_club_trip_path(@club, @trip)
    assert_not @trip.reload.settled?

    @trip.settle!
    patch unsettle_club_trip_path(@club, @trip)
    assert @trip.reload.settled?
  end
end
