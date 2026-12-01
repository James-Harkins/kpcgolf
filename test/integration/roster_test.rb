require "test_helper"

class RosterTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "Club A")
    @owner_acct = Account.create!(name: "Owner", email: "o@example.com", password: @pw)
    @owner = Golfer.create!(account: @owner_acct, club: @club, role: :owner, nickname: "Boss")
    @member_acct = Account.create!(name: "Member", email: "m@example.com", password: @pw)
    @member = Golfer.create!(account: @member_acct, club: @club, role: :default, nickname: "Lefty")

    @trip = @club.trips.create!(name: "2026")
    @trip.activate!
    @night = @trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    GolferTrip.create!(golfer: @member, trip: @trip, cost: 100, balance: 100)
    @member.golfer_nights.create!(night: @night)
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "any member sees the roster with itineraries" do
    login(@member_acct)
    get club_roster_path(@club)
    assert_response :success
    assert_select "span", text: "Lefty"
    assert_select "div", text: /1 night/
  end

  test "an admin sees balances but a default member does not" do
    login(@owner_acct)
    get club_roster_path(@club)
    assert_select "strong", text: "$100"

    login(@member_acct)
    get club_roster_path(@club)
    assert_select "strong", text: "$100", count: 0
  end

  test "a non-member cannot see another club's roster" do
    other = Club.create!(name: "Club B")
    login(@member_acct)
    get club_roster_path(other)
    assert_response :not_found
  end
end
