require "test_helper"

class SetupChecklistTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @owner = Account.create!(first_name: "O", email: "o@example.com", password: @pw)
    @club = Club.create!(name: "Club A")
    Golfer.create!(account: @owner, club: @club, role: :owner)
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "a club with no trips shows the first-trip checklist with trip-level steps locked" do
    login(@owner)
    get club_dashboard_path(@club)

    assert_select "h2", text: /Set up your first trip/
    assert_select "a[href=?]", new_club_trip_path(@club), text: "Create a trip"
    # Club-level steps are actionable before a trip exists.
    assert_select "a[href=?]", club_settings_path(@club)
    assert_select "a[href=?]", club_courses_path(@club)
    # Trip-level steps are locked until a trip exists.
    assert_select "span", text: "Create a trip first"
  end

  test "a kpc draft trip offers the deposit step and marks completed steps done" do
    trip = @club.trips.create!(name: "KPC 2027", planning_format: :kpc)
    login(@owner)
    get club_dashboard_path(@club)

    assert_select "h2", text: /Get KPC 2027 ready to open/
    assert_select "p", text: /Set a deposit due date/
    # Both required itinerary steps get the green primary button.
    assert_select "a.btn-primary[href=?]", new_club_trip_round_path(@club, trip), text: "Add a round"
    assert_select "a.btn-primary[href=?]", new_club_trip_night_path(@club, trip), text: "Add a night"

    trip.nights.create!(stay_on: Date.new(2027, 6, 1), cost: 100)
    get club_dashboard_path(@club)
    # The nights step is now done, so its add-a-night CTA is gone and rounds still shows.
    assert_select "a[href=?]", new_club_trip_night_path(@club, trip), count: 0
    assert_select "a[href=?]", new_club_trip_round_path(@club, trip), text: "Add a round"
  end

  test "an even_split live trip hides deposits and explains costs don't drive pricing" do
    @club.trips.create!(name: "Commie 2027", planning_format: :even_split, even_split_basis: :live)
    login(@owner)
    get club_dashboard_path(@club)

    assert_select "p", text: /Set a deposit due date/, count: 0
    assert_select "p", text: /doesn't drive pricing in this model/
  end

  test "an even_split trip with no basis yet flags the cost format as unfinished" do
    trip = @club.trips.create!(name: "Commie 2027", planning_format: :even_split)
    login(@owner)
    get club_dashboard_path(@club)

    assert_select "a[href=?]", edit_club_trip_path(@club, trip), text: "Finish cost setup"
  end
end
