require "test_helper"

class TripManagementTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @owner_a = Account.create!(first_name: "A", email: "a@example.com", password: @pw)
    @owner_b = Account.create!(first_name: "B", email: "b@example.com", password: @pw)
    @club_a = Club.create!(name: "Club A")
    @club_b = Club.create!(name: "Club B")
    Golfer.create!(account: @owner_a, club: @club_a, role: :owner)
    Golfer.create!(account: @owner_b, club: @club_b, role: :owner)
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "owner sets up a trip end to end and the views render" do
    login(@owner_a)

    get new_club_trip_path(@club_a)
    assert_response :success

    assert_difference "@club_a.trips.count", 1 do
      post club_trips_path(@club_a), params: { trip: { name: "2026 Trip", planning_format: "kpc" } }
    end
    trip = @club_a.trips.last

    get club_trip_path(@club_a, trip)
    assert_response :success

    course = @club_a.courses.create!(name: "Pebble", region: "Monterey")
    assert_difference "trip.rounds.count", 1 do
      post club_trip_rounds_path(@club_a, trip), params: { round: { cost: 120, course_id: course.id } }
    end
    assert_difference "trip.nights.count", 1 do
      post club_trip_nights_path(@club_a, trip), params: { night: { cost: 100 } }
    end

    patch activate_club_trip_path(@club_a, trip)
    assert trip.reload.active
  end

  test "the night form renders with the cost estimator" do
    login(@owner_a)
    trip = @club_a.trips.create!(name: "2026 Trip")
    get new_club_trip_night_path(@club_a, trip)
    assert_response :success
    assert_select "[data-controller='cost-estimator']"
    assert_select "summary", text: /Estimate it/
  end

  test "opening a trip for registration needs both a round and a night" do
    login(@owner_a)
    trip = @club_a.trips.create!(name: "Bandon 2028", planning_format: :kpc)
    trip.rounds.create!(cost: 120) # a round but no night

    patch activate_club_trip_path(@club_a, trip)
    assert_not trip.reload.active, "a rounds-only trip can't open"
    assert_redirected_to club_dashboard_path(@club_a)
    assert_match "Add at least one round and one night", flash[:alert]

    trip.nights.create!(stay_on: Date.new(2028, 6, 1), cost: 100)
    patch activate_club_trip_path(@club_a, trip)
    assert trip.reload.active, "opens once both exist"
  end

  test "the dashboard surfaces a draft trip for the committee but not default golfers" do
    draft = @club_a.trips.create!(name: "Draft 2027", planning_format: :kpc) # created but not activated => draft

    login(@owner_a)
    get club_dashboard_path(@club_a)
    assert_select "h2", text: /Get Draft 2027 ready to open/
    assert_select "a[href=?]", new_club_trip_round_path(@club_a, draft)

    member_acct = Account.create!(first_name: "D", email: "d@example.com", password: @pw)
    Golfer.create!(account: member_acct, club: @club_a, role: :default)
    login(member_acct)
    get club_dashboard_path(@club_a)
    assert_select "h2", text: /ready to open/, count: 0
    assert_select "a[href=?]", new_club_trip_round_path(@club_a, draft), count: 0
  end

  test "the trip edit form flags the first-night toggle only when whole-trip bookings exist" do
    login(@owner_a)
    trip = @club_a.trips.create!(name: "2026")
    trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)

    get edit_club_trip_path(@club_a, trip)
    assert_select "form[data-first-night-toggle-warn-value=?]", "false"

    member = Golfer.create!(account: Account.create!(first_name: "M", email: "m@example.com", password: @pw), club: @club_a, role: :default)
    GolferTrip.create!(golfer: member, trip: trip, cost: 100, balance: 100, is_full_trip: true)

    get edit_club_trip_path(@club_a, trip)
    assert_select "form[data-first-night-toggle-warn-value=?]", "true"
  end

  test "a logged-in non-member cannot view or mutate another club's trip" do
    trip_b = @club_b.trips.create!(name: "B Trip")
    login(@owner_a)

    get club_trip_path(@club_b, trip_b)
    assert_response :not_found

    assert_no_difference "trip_b.rounds.count" do
      post club_trip_rounds_path(@club_b, trip_b), params: { round: { cost: 50 } }
    end
    assert_response :not_found
  end

  test "creating a trip requires choosing a cost format" do
    login(@owner_a)
    assert_no_difference "@club_a.trips.count" do
      post club_trips_path(@club_a), params: { trip: { name: "Formatless", planning_format: "" } }
    end
    assert_response :unprocessable_entity
    assert_match "choose how this trip", response.body
  end

  test "an even_split budget trip stores the budget in dollars" do
    login(@owner_a)
    post club_trips_path(@club_a), params: { trip: {
      name: "Commie", planning_format: "even_split", even_split_basis: "budget", budget: "12000"
    } }
    trip = @club_a.trips.last
    assert trip.even_split?
    assert trip.basis_budget?
    assert_equal 12_000, trip.budget
  end

  test "a trip stores a final payment due date" do
    login(@owner_a)
    post club_trips_path(@club_a), params: { trip: {
      name: "Due Date Trip", planning_format: "kpc", balance_due_date: "2027-03-17"
    } }
    assert_equal Date.new(2027, 3, 17), @club_a.trips.last.balance_due_date
  end

  test "a non-even_split trip drops any stray basis and budget" do
    login(@owner_a)
    post club_trips_path(@club_a), params: { trip: {
      name: "KPC", planning_format: "kpc", even_split_basis: "budget", budget: "9999"
    } }
    trip = @club_a.trips.last
    assert trip.kpc?
    assert_nil trip.even_split_basis
    assert_nil trip.budget
  end

  test "editing the budget reprices the whole even_split roster" do
    login(@owner_a)
    trip = @club_a.trips.create!(name: "Commie", planning_format: :even_split, even_split_basis: :budget, budget: 3000)
    golfer = Golfer.create!(account: Account.create!(first_name: "G", email: "g@example.com", password: @pw), club: @club_a, role: :default)
    GolferTrip.create!(golfer: golfer, trip: trip, cost: 0, balance: 0).reprice!
    assert_equal 3000, golfer.golfer_trips.find_by(trip: trip).cost

    patch club_trip_path(@club_a, trip), params: { trip: { name: "Commie", planning_format: "even_split", even_split_basis: "budget", budget: "1500" } }
    assert_equal 1500, golfer.golfer_trips.find_by(trip: trip).reload.cost
  end

  test "the cost format locks once a golfer has registered" do
    login(@owner_a)
    trip = @club_a.trips.create!(name: "Commie", planning_format: :even_split, even_split_basis: :budget, budget: 3000)
    golfer = Golfer.create!(account: Account.create!(first_name: "G", email: "g@example.com", password: @pw), club: @club_a, role: :default)
    GolferTrip.create!(golfer: golfer, trip: trip, cost: 3000, balance: 3000)

    patch club_trip_path(@club_a, trip), params: { trip: { name: "Commie", planning_format: "kpc" } }
    assert_redirected_to edit_club_trip_path(@club_a, trip)
    assert_equal "even_split", trip.reload.planning_format, "the format didn't change"
  end

  test "a default member cannot create trips" do
    member = Account.create!(first_name: "M", email: "m@example.com", password: @pw)
    Golfer.create!(account: member, club: @club_a, role: :default)
    login(member)

    assert_no_difference "@club_a.trips.count" do
      post club_trips_path(@club_a), params: { trip: { name: "Sneaky" } }
    end
    assert_redirected_to club_dashboard_path(@club_a)
  end

  test "a round cannot borrow a course from another club" do
    login(@owner_a)
    trip_a = @club_a.trips.create!(name: "A Trip")
    foreign_course = @club_b.courses.create!(name: "B Course", region: "Elsewhere")

    assert_no_difference "trip_a.rounds.count" do
      post club_trip_rounds_path(@club_a, trip_a), params: { round: { cost: 120, course_id: foreign_course.id } }
    end
    assert_response :unprocessable_entity
  end

  test "an admin can mark a trip complete once it is over and finalized" do
    login(@owner_a)
    trip = @club_a.trips.create!(name: "Past Trip")
    trip.nights.create!(stay_on: Date.current - 1, cost: 100)
    trip.settle! # finalize the books first; completion is gated on it

    get club_trip_path(@club_a, trip)
    assert_select "form[action=?]", complete_club_trip_path(@club_a, trip)

    patch complete_club_trip_path(@club_a, trip)
    assert trip.reload.completed
  end

  test "a non-owner admin cannot create, edit, set up, or delete a trip" do
    admin = Account.create!(first_name: "Adm", email: "adm2@example.com", password: @pw)
    Golfer.create!(account: admin, club: @club_a, role: :admin)
    login(admin)

    assert_no_difference "@club_a.trips.count" do
      post club_trips_path(@club_a), params: { trip: { name: "Admin Trip", planning_format: "kpc" } }
    end
    assert_redirected_to club_dashboard_path(@club_a)

    trip = @club_a.trips.create!(name: "Owned", planning_format: :kpc)
    patch club_trip_path(@club_a, trip), params: { trip: { name: "Renamed" } }
    assert_equal "Owned", trip.reload.name, "an admin can't edit the trip"

    assert_no_difference "trip.rounds.count" do
      post club_trip_rounds_path(@club_a, trip), params: { round: { cost: 100 } }
    end
    assert_no_difference "trip.nights.count" do
      post club_trip_nights_path(@club_a, trip), params: { night: { cost: 100 } }
    end

    delete club_trip_path(@club_a, trip), params: { confirm: @club_a.name }
    assert @club_a.trips.exists?(trip.id), "an admin can't delete the trip"
  end

  test "a non-owner admin cannot mark a trip complete" do
    admin = Account.create!(first_name: "Adm", email: "adm@example.com", password: @pw)
    Golfer.create!(account: admin, club: @club_a, role: :admin)
    trip = @club_a.trips.create!(name: "Past Trip")
    trip.nights.create!(stay_on: Date.current - 1, cost: 100)
    trip.settle!
    login(admin)

    patch complete_club_trip_path(@club_a, trip)
    assert_not trip.reload.completed
    assert_redirected_to club_dashboard_path(@club_a)
  end

  test "the mark-complete button is hidden before the trip ends" do
    login(@owner_a)
    trip = @club_a.trips.create!(name: "Future Trip")
    trip.nights.create!(stay_on: Date.current + 5, cost: 100)

    get club_trip_path(@club_a, trip)
    assert_select "form[action=?]", complete_club_trip_path(@club_a, trip), count: 0
  end

  test "a default member cannot complete a trip" do
    member = Account.create!(first_name: "M", email: "mm@example.com", password: @pw)
    Golfer.create!(account: member, club: @club_a, role: :default)
    trip = @club_a.trips.create!(name: "T")
    trip.nights.create!(stay_on: Date.current - 1, cost: 100)
    login(member)

    patch complete_club_trip_path(@club_a, trip)
    assert_not trip.reload.completed
    assert_redirected_to club_dashboard_path(@club_a)
  end
end
