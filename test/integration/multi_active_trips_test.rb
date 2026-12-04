require "test_helper"

# A club can run several trips at once; each is its own hub on the dashboard and a golfer
# registers for each independently.
class MultiActiveTripsTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "Club A")
    @owner = Golfer.create!(account: account("owner"), club: @club, role: :owner)
    @member = Golfer.create!(account: account("member"), club: @club, role: :default)

    @spring = active_trip("Spring", Date.new(2027, 4, 1))
    @fall   = active_trip("Fall", Date.new(2027, 9, 1))
  end

  def account(local)
    Account.create!(first_name: local.capitalize, email: "#{local}@example.com", password: @pw)
  end

  def active_trip(name, date)
    trip = @club.trips.create!(name: name, starts_on: date)
    trip.nights.create!(stay_on: date, cost: 100)
    trip.activate!
    trip
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "the dashboard lists every active trip" do
    login(@member.account)
    get club_dashboard_path(@club)
    assert_response :success
    assert_match "Spring", response.body
    assert_match "Fall", response.body
  end

  test "multiple active trips render as tabs in one container, earliest first" do
    login(@member.account)
    get club_dashboard_path(@club)
    assert_select "[data-controller='tabs'] button[data-tabs-target='tab']", 2
    tab_labels = css_select("[data-tabs-target='tab']").map { |node| node.text.strip }
    assert_equal [ "Spring", "Fall" ], tab_labels # starts_on ascending
    assert_select "[data-tabs-target='panel'][data-tab='trip-#{@spring.id}']"
    assert_select "[data-tabs-target='panel'][data-tab='trip-#{@fall.id}']"
  end

  test "a golfer registers for each active trip independently" do
    login(@member.account)
    assert_difference "GolferTrip.count", 1 do
      post club_trip_register_path(@club, @spring), params: { full_trip: "1" }
    end
    assert_difference "GolferTrip.count", 1 do
      post club_trip_register_path(@club, @fall), params: { full_trip: "1" }
    end
    assert @member.golfer_trips.exists?(trip: @spring)
    assert @member.golfer_trips.exists?(trip: @fall)
  end

  test "finances are scoped to the chosen trip" do
    GolferTrip.create!(golfer: @member, trip: @spring, cost: 100, balance: 100)
    login(@owner.account)

    get club_finances_path(@club, trip_id: @spring.id)
    assert_response :success
    assert_match "Spring", response.body

    get club_finances_path(@club, trip_id: @fall.id)
    assert_response :success
    assert_match "Fall", response.body
  end

  test "another club's trip id is a 404 on finances" do
    other = Club.create!(name: "Club B")
    other_trip = other.trips.create!(name: "B")
    login(@owner.account)

    get club_finances_path(@club, trip_id: other_trip.id)
    assert_response :not_found
  end
end
