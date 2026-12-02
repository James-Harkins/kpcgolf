require "test_helper"

class AttendanceTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "Club A")
    @owner_acct = Account.create!(first_name: "Owner", email: "owner@example.com", password: @pw)
    @owner = Golfer.create!(account: @owner_acct, club: @club, role: :owner)
    @member_acct = Account.create!(first_name: "Member", email: "member@example.com", password: @pw)
    @member = Golfer.create!(account: @member_acct, club: @club, role: :default)

    @trip = @club.trips.create!(name: "2026")
    night = @trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    GolferTrip.create!(golfer: @member, trip: @trip, cost: 100, balance: 100)
    @member.golfer_nights.create!(night: night)
    @trip.activate!
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "an admin views attendance" do
    login(@owner_acct)
    get club_attendance_path(@club, trip_id: @trip.id)
    assert_response :success
    assert_match @member.display_name, response.body
  end

  test "finances renders the richer summary" do
    login(@owner_acct)
    get club_finances_path(@club, trip_id: @trip.id)
    assert_response :success
    assert_match "Man-nights", response.body
    assert_match "Financial summary", response.body
    assert_match "Unpaid", response.body
    assert_match "Expenses", response.body
  end

  test "a default golfer cannot view attendance" do
    login(@member_acct)
    get club_attendance_path(@club, trip_id: @trip.id)
    assert_redirected_to club_dashboard_path(@club)
  end

  test "another club's owner gets 404 on attendance" do
    other = Club.create!(name: "Club B")
    other_acct = Account.create!(first_name: "O", email: "o@example.com", password: @pw)
    Golfer.create!(account: other_acct, club: other, role: :owner)
    login(other_acct)
    get "/c/#{@club.slug}/attendance"
    assert_response :not_found
  end
end
