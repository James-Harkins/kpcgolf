require "test_helper"

class BedAssignmentsTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "Club A")
    @owner_acct = Account.create!(first_name: "Owner", email: "owner@example.com", password: @pw)
    @owner = Golfer.create!(account: @owner_acct, club: @club, role: :owner)
    @admin_acct = Account.create!(first_name: "Admin", email: "admin@example.com", password: @pw)
    @admin = Golfer.create!(account: @admin_acct, club: @club, role: :admin)

    @trip = @club.trips.create!(name: "2026")
    @n1 = @trip.nights.create!(stay_on: Date.new(2026, 7, 1), cost: 100)
    @n2 = @trip.nights.create!(stay_on: Date.new(2026, 7, 2), cost: 100)
    @house = @trip.houses.create!(name: "Main")
    @bedroom = @house.bedrooms.create!(name: "Master")
    @bed1 = @bedroom.beds.create!(description: "King", capacity: 1, rank: 1)
    @bed2 = @bedroom.beds.create!(description: "Twin", capacity: 1, rank: 2)

    @g1 = make_member("g1@example.com", [ @n1, @n2 ])
    @g2 = make_member("g2@example.com", [ @n1, @n2 ])
  end

  def make_member(email, nights, full_trip: false)
    acct = Account.create!(first_name: email, email: email, password: @pw)
    golfer = Golfer.create!(account: acct, club: @club, role: :default)
    gt = golfer.golfer_trips.create!(trip: @trip, cost: 200, balance: 200, is_full_trip: full_trip)
    nights.each { |n| golfer.golfer_nights.create!(night: n) }
    gt
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "an admin views the index and the week grid" do
    login(@admin_acct)
    get club_trip_bed_assignments_path(@club, @trip)
    assert_response :success
    get club_trip_bed_assignments_week_path(@club, @trip)
    assert_response :success
  end

  test "saving assigns beds and sets reserved_all_week" do
    login(@admin_acct)
    patch club_trip_bed_assignments_path(@club, @trip), params: {
      beds: { @bed1.id.to_s => [ @g1.id.to_s ], @bed2.id.to_s => [ @g2.id.to_s ] },
      reserved_all_week: [ @g1.id.to_s ]
    }
    assert_redirected_to club_trip_bed_assignments_path(@club, @trip)
    assert_equal @bed1.id, @g1.reload.bed_id
    assert_equal @bed2.id, @g2.reload.bed_id
    assert @g1.reserved_all_week?
    assert_not @g2.reserved_all_week?
  end

  test "committee and full-trip golfers stay reserved through a save without their checkbox" do
    admin_gt = @admin.golfer_trips.create!(trip: @trip, cost: 0, balance: 0, is_paid: true)
    @admin.golfer_nights.create!(night: @n1) # admin attends only one night
    partial = make_member("partial@example.com", [ @n1 ])
    full_gt = make_member("fw@example.com", [ @n1, @n2 ], full_trip: true)
    login(@admin_acct)

    patch club_trip_bed_assignments_path(@club, @trip), params: { beds: {}, reserved_all_week: [] }

    assert admin_gt.reload.reserved_all_week?, "an admin holds a bed all week even attending one night"
    assert full_gt.reload.reserved_all_week?, "a whole-trip golfer holds a bed all week"
    assert_not partial.reload.reserved_all_week?, "a partial golfer is not auto-reserved"
  end

  test "the same golfer in two beds is rejected whole" do
    login(@admin_acct)
    patch club_trip_bed_assignments_path(@club, @trip), params: {
      beds: { @bed1.id.to_s => [ @g1.id.to_s ], @bed2.id.to_s => [ @g1.id.to_s ] }
    }
    assert_redirected_to club_trip_bed_assignments_path(@club, @trip)
    assert_nil @g1.reload.bed_id
  end

  test "two overlapping golfers in one capacity-1 bed is rejected whole" do
    login(@admin_acct)
    patch club_trip_bed_assignments_path(@club, @trip), params: {
      beds: { @bed1.id.to_s => [ @g1.id.to_s, @g2.id.to_s ] }
    }
    assert_redirected_to club_trip_bed_assignments_path(@club, @trip)
    assert_nil @g1.reload.bed_id
    assert_nil @g2.reload.bed_id
  end

  test "a non-admin golfer cannot reach bed assignments" do
    member_acct = Account.create!(first_name: "M", email: "m@example.com", password: @pw)
    Golfer.create!(account: member_acct, club: @club, role: :default)
    login(member_acct)
    get club_trip_bed_assignments_path(@club, @trip)
    assert_redirected_to club_dashboard_path(@club)
  end

  test "another club's admin cannot reach this trip's beds" do
    other_club = Club.create!(name: "Club B")
    other_acct = Account.create!(first_name: "Other", email: "other@example.com", password: @pw)
    Golfer.create!(account: other_acct, club: other_club, role: :admin)
    login(other_acct)

    get club_trip_bed_assignments_path(@club, @trip)
    assert_response :not_found
    get club_trip_bed_assignments_week_path(@club, @trip)
    assert_response :not_found
    patch club_trip_bed_assignments_path(@club, @trip), params: { beds: { @bed1.id.to_s => [ @g1.id.to_s ] } }
    assert_response :not_found
    assert_nil @g1.reload.bed_id
  end

  test "with monetization on, beds need the unlock" do
    ENV["MONETIZATION_ENABLED"] = "true"
    login(@admin_acct)

    get club_trip_bed_assignments_path(@club, @trip)
    assert_redirected_to club_trip_unlock_path(@club, @trip, "beds")

    @trip.trip_unlocks.create!(feature: "beds")
    get club_trip_bed_assignments_path(@club, @trip)
    assert_response :success
  ensure
    ENV.delete("MONETIZATION_ENABLED")
  end
end
