require "test_helper"

class RegistrationTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "Club A")
    @owner_acct = Account.create!(first_name: "O", email: "o@example.com", password: @pw)
    @owner = Golfer.create!(account: @owner_acct, club: @club, role: :owner)
    @member_acct = Account.create!(first_name: "M", email: "m@example.com", password: @pw)
    @member = Golfer.create!(account: @member_acct, club: @club, role: :default)

    @trip = @club.trips.create!(name: "2026")
    @trip.activate!
    @course = @club.courses.create!(name: "Pebble", region: "Monterey")
    @n1 = @trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    @n2 = @trip.nights.create!(stay_on: Date.new(2026, 6, 2), cost: 100)
    @r1 = @trip.rounds.create!(course: @course, plays_on: Date.new(2026, 6, 1), cost: 120)
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "a registered member sees treasurer payment instructions on the dashboard" do
    @club.update!(treasurer: @owner, treasurer_venmo: "@club-pay")
    login(@member_acct)

    get club_dashboard_path(@club)
    assert_select "h2", text: "How to pay", count: 0

    GolferTrip.create!(golfer: @member, trip: @trip, cost: 300, balance: 300)
    get club_dashboard_path(@club)
    assert_select "h2", text: "How to pay"
    assert_match "@club-pay", response.body
  end

  test "a registered member sees a collapsible personal itinerary with only their own rounds" do
    @r1.update!(tee_time: "8:30")
    spyglass = @club.courses.create!(name: "Spyglass", region: "Monterey")
    skipped = @trip.rounds.create!(course: spyglass, plays_on: Date.new(2026, 6, 2), cost: 120)
    GolferTrip.create!(golfer: @member, trip: @trip, cost: 300, balance: 300)
    @member.golfer_rounds.create!(round: @r1) # plays Pebble, not Spyglass
    other_acct = Account.create!(first_name: "Other", last_name: "Golfer", email: "other@example.com", password: @pw)
    other = Golfer.create!(account: other_acct, club: @club, role: :default)
    GolferTrip.create!(golfer: other, trip: @trip, cost: 300, balance: 300, is_full_trip: true)
    login(@member_acct)

    get club_dashboard_path(@club)
    assert_select "summary", text: /Itinerary/
    assert_match "Pebble", response.body       # the round they play
    assert_match "tee 8:30", response.body      # tee time rendered when present
    assert_no_match "Spyglass", response.body   # a round they don't play is hidden
    assert_no_match "Other Golfer", response.body # personal, not the whole group
  end

  test "a registered member with a balance gets a pay-by-card option when the club is Stripe-connected" do
    @club.update!(stripe_account_id: "acct_1", stripe_charges_enabled: true)
    gt = GolferTrip.create!(golfer: @member, trip: @trip, cost: 300, balance: 300)
    login(@member_acct)
    get club_dashboard_path(@club)
    assert_select "form[action=?]", card_payment_club_golfer_trip_path(@club, gt)
  end

  test "the sign-up page notes meals and reflects the first-night toggle" do
    login(@member_acct)
    get club_trip_register_path(@club, @trip)
    assert_match "include lodging and group meals", response.body
    assert_match "comps your first night", response.body

    @trip.update!(first_night_free: false)
    get club_trip_register_path(@club, @trip)
    assert_match "include lodging and group meals", response.body
    assert_no_match "comps your first night", response.body
  end

  test "the signup form carries the live cost counter data" do
    login(@member_acct)
    get club_trip_register_path(@club, @trip)
    assert_select "form[data-controller~='signup-cost']"
    assert_select "form[data-signup-cost-admin-value='false']"
    assert_select "form[data-signup-cost-first-night-free-value='true']"
    assert_select "form[data-signup-cost-night-count-value='2']"
    assert_select "form[data-signup-cost-first-night-cost-value='100.0']"
    assert_select "[data-signup-cost-target='total']"
    assert_select "input[data-signup-cost-target='night'][data-cost='100.0']", count: 2
    assert_match "Estimated cost", response.body
  end

  test "admins see the cost counter flagged as at-cost" do
    login(@owner_acct)
    get club_trip_register_path(@club, @trip)
    assert_select "form[data-signup-cost-admin-value='true']"
    assert_match "You ride at cost", response.body
  end

  test "the signup header shows the full date range, not just the start" do
    login(@member_acct)
    get club_trip_register_path(@club, @trip)
    assert_match "June 1 - 3, 2026", response.body # nights Jun 1-2 => checkout Jun 3
  end

  test "an a-la-carte round shows pay-the-course and adds nothing to the counter" do
    ala = @trip.rounds.create!(course: @course, plays_on: Date.new(2026, 6, 2), cost: 150, a_la_carte: true)
    login(@member_acct)
    get club_trip_register_path(@club, @trip)
    assert_select "input[type=checkbox][value=?][data-cost='0.0']", ala.id.to_s
    assert_match "À la carte", response.body
  end

  test "the registration form renders for a member" do
    @trip.update!(deposit_due_date: Date.new(2026, 5, 1))
    login(@member_acct)
    get club_trip_register_path(@club, @trip)
    assert_response :success
    assert_select "legend", text: "Nights"
  end

  test "a default golfer registers for a subset and the cost is the sum" do
    login(@member_acct)
    assert_difference "GolferTrip.count", 1 do
      post club_trip_register_path(@club, @trip), params: { nights: [ @n1.id ], rounds: [ @r1.id ] }
    end
    gt = @member.golfer_trips.find_by(trip: @trip)
    assert_equal 220, gt.cost
    assert_equal 220, gt.balance
    assert_not gt.is_paid
    assert_not gt.is_full_trip
    assert_redirected_to club_dashboard_path(@club)
  end

  test "Whole Enchilada selects everything and comps the first night" do
    login(@member_acct)
    post club_trip_register_path(@club, @trip), params: { full_trip: "1" }
    gt = @member.golfer_trips.find_by(trip: @trip)
    assert gt.is_full_trip
    assert_equal 2, @member.golfer_nights.count
    assert_equal 1, @member.golfer_rounds.count
    assert_equal 220, gt.cost # 100 + 100 + 120 - 100 (first night comped)
    assert gt.reserved_all_week?, "a whole-trip golfer holds a bed all week"
  end

  test "deposit policy must be acknowledged when a deposit date is set" do
    @trip.update!(deposit_due_date: Date.new(2026, 5, 1))
    login(@member_acct)

    assert_no_difference "GolferTrip.count" do
      post club_trip_register_path(@club, @trip), params: { nights: [ @n1.id ] }
    end
    assert_redirected_to club_trip_register_path(@club, @trip)

    assert_difference "GolferTrip.count", 1 do
      post club_trip_register_path(@club, @trip), params: { nights: [ @n1.id ], deposit_policy_acknowledged: "1" }
    end
    assert @member.golfer_trips.find_by(trip: @trip).deposit_policy_acknowledged_at.present?
  end

  test "owners ride free and hold a spot all week" do
    login(@owner_acct)
    post club_trip_register_path(@club, @trip), params: { full_trip: "1" }
    gt = @owner.golfer_trips.find_by(trip: @trip)
    assert_equal 0, gt.cost
    assert gt.is_paid
    assert gt.reserved_all_week
  end

  test "an owner who signs onto an already-full night gets an over-capacity warning" do
    @trip.houses.create!(name: "H").bedrooms.create!(name: "B").beds.create!(capacity: 1, rank: 1)
    GolferTrip.create!(golfer: @member, trip: @trip, cost: 100, balance: 100)
    @member.golfer_nights.create!(night: @n1) # fills the only spot on night 1
    assert_includes @trip.full_night_ids, @n1.id

    login(@owner_acct)
    post club_trip_register_path(@club, @trip), params: { nights: [ @n1.id ] }
    assert_redirected_to club_dashboard_path(@club)
    follow_redirect!
    assert_match "over capacity", response.body # the owner is exempt but warned
    assert @owner.golfer_trips.exists?(trip: @trip), "the signup still goes through"
  end

  test "registration is closed until the trip has nights or rounds" do
    @trip.nights.destroy_all
    @trip.rounds.destroy_all

    login(@member_acct)
    assert_no_difference "GolferTrip.count" do
      post club_trip_register_path(@club, @trip), params: { full_trip: "1" }
    end
    assert_redirected_to club_dashboard_path(@club)
  end

  test "registration opens automatically once a round exists" do
    @trip.nights.destroy_all
    @trip.rounds.destroy_all
    assert_not @trip.registration_open?
    @trip.rounds.create!(course: @course, cost: 120)
    assert @trip.registration_open?
  end

  test "a golfer can't register twice or with no selection" do
    login(@member_acct)
    post club_trip_register_path(@club, @trip), params: { full_trip: "1" }

    assert_no_difference "GolferTrip.count" do
      post club_trip_register_path(@club, @trip), params: { nights: [ @n1.id ] }
    end

    @member.golfer_trips.destroy_all
    assert_no_difference "GolferTrip.count" do
      post club_trip_register_path(@club, @trip), params: {}
    end
    assert_redirected_to club_trip_register_path(@club, @trip)
  end

  test "a non-member cannot reach another club's registration" do
    other = Club.create!(name: "Club B")
    other_trip = other.trips.create!(name: "B")
    other_trip.activate!
    login(@member_acct)

    get club_trip_register_path(other, other_trip)
    assert_response :not_found
    assert_no_difference "GolferTrip.count" do
      post club_trip_register_path(other, other_trip), params: { full_trip: "1" }
    end
    assert_response :not_found
  end

  # One capacity-1 bed filled by another golfer makes @n1 a full night.
  def fill_first_night!
    @trip.houses.create!(name: "Main").bedrooms.create!(name: "R1").beds.create!(capacity: 1, rank: 1)
    hog = Golfer.create!(account: Account.create!(first_name: "Hog", email: "hog@example.com", password: @pw), club: @club, role: :default)
    GolferTrip.create!(golfer: hog, trip: @trip, cost: 100, balance: 100)
    hog.golfer_nights.create!(night: @n1)
    assert_includes @trip.full_night_ids, @n1.id
  end

  test "a default golfer is rejected from a full night" do
    fill_first_night!
    login(@member_acct)
    assert_no_difference "GolferTrip.count" do
      post club_trip_register_path(@club, @trip), params: { nights: [ @n1.id ] }
    end
    assert_redirected_to club_trip_register_path(@club, @trip)
    assert_match(/full/i, flash[:alert])
  end

  test "the Whole Enchilada button is rejected when any night is full" do
    fill_first_night!
    login(@member_acct)
    assert_no_difference "GolferTrip.count" do
      post club_trip_register_path(@club, @trip), params: { full_trip: "1" }
    end
    assert_redirected_to club_trip_register_path(@club, @trip)
  end

  test "a default golfer can still take a night that isn't full" do
    fill_first_night!
    login(@member_acct)
    assert_difference "GolferTrip.count", 1 do
      post club_trip_register_path(@club, @trip), params: { nights: [ @n2.id ] }
    end
    assert_redirected_to club_dashboard_path(@club)
  end

  test "admins are exempt from the full-night block" do
    fill_first_night!
    login(@owner_acct)
    assert_difference "GolferTrip.count", 1 do
      post club_trip_register_path(@club, @trip), params: { full_trip: "1" }
    end
    assert @owner.golfer_nights.exists?(night: @n1)
  end

  test "the form disables a full night and the whole-trip button for default golfers" do
    fill_first_night!
    login(@member_acct)
    get club_trip_register_path(@club, @trip)
    assert_select "input[type=checkbox][value=?][disabled]", @n1.id.to_s
    assert_select "input[type=checkbox][value=?]:not([disabled])", @n2.id.to_s
    assert_select "button[name=full_trip][disabled]"
  end

  test "the whole-trip button shows its label, not its submit value" do
    login(@member_acct)
    get club_trip_register_path(@club, @trip)
    assert_select "button[name=full_trip][value=?]", "1", text: /Whole Enchilada/
  end

  test "the signup form warns about self-lodging for a round on a full night" do
    fill_first_night!
    login(@member_acct)
    get club_trip_register_path(@club, @trip)
    assert_select "[data-lodging-warning-target=box]"
    # @r1 plays on the same date as the full night @n1
    assert_select "input[type=checkbox][value=?][data-full-night-date]", @r1.id.to_s
  end

  test "a forged night id from another trip is ignored" do
    other = Club.create!(name: "Club B")
    other_trip = other.trips.create!(name: "B")
    foreign_night = other_trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 999)
    login(@member_acct)

    post club_trip_register_path(@club, @trip), params: { nights: [ @n1.id, foreign_night.id ] }
    gt = @member.golfer_trips.find_by(trip: @trip)
    assert_equal 100, gt.cost
    assert_not @member.golfer_nights.exists?(night_id: foreign_night.id)
  end
end
