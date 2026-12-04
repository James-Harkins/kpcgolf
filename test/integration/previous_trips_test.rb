require "test_helper"

class PreviousTripsTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "Club A")
    @owner_acct = Account.create!(first_name: "Owner", email: "owner@example.com", password: @pw)
    @owner = Golfer.create!(account: @owner_acct, club: @club, role: :owner)
    @member_acct = Account.create!(first_name: "Member", email: "member@example.com", password: @pw)
    @member = Golfer.create!(account: @member_acct, club: @club, role: :default)

    @trip = @club.trips.create!(name: "Pebble 2024")
    GolferTrip.create!(golfer: @member, trip: @trip, cost: 300)
    @trip.expenses.create!(golfer: @owner, description: "House", amount: 500)
    @trip.complete!
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "an admin sees completed trips with their snapshot, expenses, and no settle-up box" do
    login(@owner_acct)
    get club_previous_trips_path(@club)
    assert_response :success
    assert_match "Pebble 2024", response.body
    assert_match "Revenue", response.body
    assert_select "button", text: "Expenses"
    assert_match "House", response.body            # the expense line
    assert_no_match "Settle up", response.body     # the settle-up box is gone
  end

  test "with monetization on a locked trip shows the history teaser, not its analytics" do
    ENV["MONETIZATION_ENABLED"] = "true"
    login(@owner_acct)
    get club_previous_trips_path(@club)
    assert_response :success
    assert_match "Trip history is locked", response.body
    assert_select "a[href=?]", club_trip_unlock_path(@club, @trip, "history")
    assert_no_match "Revenue", response.body
  ensure
    ENV.delete("MONETIZATION_ENABLED")
  end

  test "with monetization on the history unlock reveals the analytics" do
    ENV["MONETIZATION_ENABLED"] = "true"
    @club.club_unlocks.create!(feature: "history")
    login(@owner_acct)
    get club_previous_trips_path(@club)
    assert_response :success
    assert_match "Revenue", response.body
    assert_no_match "history is locked", response.body
  ensure
    ENV.delete("MONETIZATION_ENABLED")
  end

  test "one club history unlock reveals every completed trip" do
    ENV["MONETIZATION_ENABLED"] = "true"
    second = @club.trips.create!(name: "Augusta 2025")
    second.complete!
    @club.club_unlocks.create!(feature: "history")
    login(@owner_acct)
    get club_previous_trips_path(@club)
    assert_response :success
    assert_no_match "history is locked", response.body
    assert_match "Augusta 2025", response.body
    assert_match "Pebble 2024", response.body
  ensure
    ENV.delete("MONETIZATION_ENABLED")
  end

  test "a default golfer cannot view previous trips" do
    login(@member_acct)
    get club_previous_trips_path(@club)
    assert_redirected_to club_dashboard_path(@club)
  end

  test "another club's owner gets 404" do
    other = Club.create!(name: "Club B")
    other_acct = Account.create!(first_name: "O", email: "o@example.com", password: @pw)
    Golfer.create!(account: other_acct, club: other, role: :owner)
    login(other_acct)
    get "/c/#{@club.slug}/previous_trips"
    assert_response :not_found
  end
end
