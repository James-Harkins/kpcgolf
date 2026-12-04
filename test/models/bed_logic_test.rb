require "test_helper"

# Parity tests for the bed-capacity + priority logic ported from ~/kpc, re-rooted on the
# club-scoped Trip/Golfer.
class BedLogicTest < ActiveSupport::TestCase
  setup do
    @club = Club.create!(name: "Crew")
    @trip = @club.trips.create!(name: "2026 Trip", deposit_due_date: Date.new(2026, 6, 1))
    @n1 = @trip.nights.create!(stay_on: Date.new(2026, 7, 1), cost: 100)
    @n2 = @trip.nights.create!(stay_on: Date.new(2026, 7, 2), cost: 100)
    @n3 = @trip.nights.create!(stay_on: Date.new(2026, 7, 3), cost: 100)
    @house = @trip.houses.create!(name: "Main")
    @bedroom = @house.bedrooms.create!(name: "Master")
  end

  def make_golfer(role: :default, email: "#{SecureRandom.hex(4)}@example.com")
    acct = Account.create!(first_name: "G", email: email, password: "longenoughpass1")
    Golfer.create!(account: acct, club: @club, role: role)
  end

  def register(golfer, nights:, reserved: false, cost: 0)
    gt = golfer.golfer_trips.create!(trip: @trip, cost: cost, balance: cost, reserved_all_week: reserved)
    nights.each { |n| golfer.golfer_nights.create!(night: n) }
    gt
  end

  test "total_bed_spots sums capacities across the trip" do
    @bedroom.beds.create!(description: "King", capacity: 2, rank: 1)
    @bedroom.beds.create!(description: "Twin", capacity: 1, rank: 2)
    assert_equal 3, @trip.total_bed_spots
  end

  test "open_bed_spots is the tightest night; a full night drives it to zero" do
    @bedroom.beds.create!(description: "King", capacity: 1, rank: 1) # 1 spot total
    register(make_golfer, nights: [ @n1 ]) # only night 1 is occupied

    by_night = @trip.open_bed_spots_by_night.to_h
    assert_equal 0, by_night[@n1]
    assert_equal 1, by_night[@n2]
    assert_equal 0, @trip.open_bed_spots, "tightest night has no room"
    assert_equal 1, @trip.open_bed_spots_any_night, "a roomier night still has one"
    assert_equal [ @n1.id ], @trip.full_night_ids
  end

  test "non-overlapping golfers share one capacity-1 bed" do
    bed = @bedroom.beds.create!(description: "King", capacity: 1, rank: 1)
    early = register(make_golfer, nights: [ @n1 ])      # leaves after night 1
    late  = register(make_golfer, nights: [ @n2, @n3 ]) # arrives for night 2

    early.update!(bed: bed)
    assert late.update(bed: bed), "a non-overlapping golfer can share the same capacity-1 bed"
    assert_equal 1, GolferTrip.peak_night_load([ early, late ])
  end

  test "overlapping golfers cannot share a capacity-1 bed" do
    bed = @bedroom.beds.create!(description: "King", capacity: 1, rank: 1)
    a = register(make_golfer, nights: [ @n1, @n2 ])
    b = register(make_golfer, nights: [ @n2, @n3 ]) # overlaps on night 2

    a.update!(bed: bed)
    assert_not b.update(bed: bed)
    assert_includes b.errors[:bed], "is already at capacity"
  end

  test "reserved_all_week holds a spot on every night" do
    @bedroom.beds.create!(description: "King", capacity: 1, rank: 1)
    golfer = make_golfer(role: :admin)
    gt = register(golfer, nights: [ @n1 ], reserved: true) # attends one night but reserved all week

    assert_equal @trip.nights.pluck(:id).sort, gt.occupied_night_ids.sort
    @trip.open_bed_spots_by_night.each { |_night, open| assert_equal 0, open, "reserved golfer holds every night" }
  end

  test "bed rank is unique per trip, across houses" do
    @bedroom.beds.create!(description: "King", capacity: 1, rank: 1)
    other_house = @trip.houses.create!(name: "Overflow")
    other_bedroom = other_house.bedrooms.create!(name: "Loft")

    dup = other_bedroom.beds.build(description: "Bunk", capacity: 1, rank: 1)
    assert_not dup.valid?
    assert dup.errors[:rank].any?

    assert other_bedroom.beds.create!(description: "Bunk", capacity: 1, rank: 2)
  end

  test "bed_priority_order ranks owner/admin first, then deposit tiers, then nights" do
    owner = make_golfer(role: :owner)
    owner_gt = register(owner, nights: [ @n1 ], reserved: true)

    on_time = make_golfer
    on_time_gt = on_time.golfer_trips.create!(trip: @trip, cost: 200, balance: 0)
    on_time_gt.payments.create!(amount: 200, created_at: Time.utc(2026, 5, 1)) # tier 1

    not_met = make_golfer
    not_met_gt = not_met.golfer_trips.create!(trip: @trip, cost: 200, balance: 200) # tier 3

    order = @trip.bed_priority_order
    assert_equal [ owner_gt.id, on_time_gt.id, not_met_gt.id ], order.map(&:id)
  end

  test "self_lodging_dates flags a round played on a full night with no bed" do
    @bedroom.beds.create!(description: "King", capacity: 1, rank: 1) # 1 spot total
    register(make_golfer, nights: [ @n1 ]) # fills night 1
    round = @trip.rounds.create!(plays_on: @n1.stay_on, cost: 50)

    golfer = make_golfer
    gt = golfer.golfer_trips.create!(trip: @trip, cost: 50, balance: 50)
    golfer.golfer_rounds.create!(round: round) # plays night 1's round, books no night

    assert_equal [ @n1.id ], @trip.full_night_ids
    assert_equal [ @n1.stay_on ], gt.self_lodging_dates
  end

  test "self_lodging_dates excludes a golfer actually staying that night" do
    @bedroom.beds.create!(description: "King", capacity: 1, rank: 1)
    register(make_golfer, nights: [ @n1 ])
    round = @trip.rounds.create!(plays_on: @n1.stay_on, cost: 50)

    golfer = make_golfer
    gt = golfer.golfer_trips.create!(trip: @trip, cost: 50, balance: 50)
    golfer.golfer_rounds.create!(round: round)
    golfer.golfer_nights.create!(night: @n1) # staying the night, not self-lodging

    assert_empty gt.self_lodging_dates
  end

  test "self_lodging_dates is empty for a reserved_all_week golfer" do
    @bedroom.beds.create!(description: "King", capacity: 1, rank: 1)
    register(make_golfer, nights: [ @n1 ])
    round = @trip.rounds.create!(plays_on: @n1.stay_on, cost: 50)

    golfer = make_golfer(role: :admin)
    gt = golfer.golfer_trips.create!(trip: @trip, cost: 0, balance: 0, reserved_all_week: true)
    golfer.golfer_rounds.create!(round: round)

    assert_empty gt.self_lodging_dates
  end

  test "self_lodging_dates is empty when no night is full" do
    @bedroom.beds.create!(description: "King", capacity: 2, rank: 1) # room to spare
    round = @trip.rounds.create!(plays_on: @n1.stay_on, cost: 50)

    golfer = make_golfer
    gt = golfer.golfer_trips.create!(trip: @trip, cost: 50, balance: 50)
    golfer.golfer_rounds.create!(round: round)

    assert_empty @trip.full_night_ids
    assert_empty gt.self_lodging_dates
  end

  test "self_lodging_golfer_trips collects every self-lodging golfer with their dates" do
    @bedroom.beds.create!(description: "King", capacity: 1, rank: 1)
    register(make_golfer, nights: [ @n1 ]) # fills night 1
    round = @trip.rounds.create!(plays_on: @n1.stay_on, cost: 50)

    lodger = make_golfer
    lodger_gt = lodger.golfer_trips.create!(trip: @trip, cost: 50, balance: 50)
    lodger.golfer_rounds.create!(round: round)

    # Plays that night's round and is staying that night: not self-lodging.
    staying = make_golfer
    staying.golfer_trips.create!(trip: @trip, cost: 50, balance: 50)
    staying.golfer_rounds.create!(round: round)
    staying.golfer_nights.create!(night: @n1)

    result = @trip.self_lodging_golfer_trips
    assert_equal [ lodger_gt.id ], result.map { |gt, _dates| gt.id }
    assert_equal [ @n1.stay_on ], result.first.last
  end

  test "bed_balance_by_night goes negative when a night is oversubscribed" do
    @bedroom.beds.create!(description: "King", capacity: 1, rank: 1) # 1 spot total
    register(make_golfer, nights: [ @n1 ])                             # fills night 1
    admin = make_golfer(role: :owner)
    register(admin, nights: [ @n1 ], reserved: true)                   # exempt, pushes night 1 over

    balance = @trip.bed_balance_by_night.to_h
    assert_equal(-1, balance[@n1], "night 1 is oversubscribed by one")
    assert_equal 0, @trip.open_bed_spots_by_night.to_h[@n1], "the floored view still reads full"
    assert_includes @trip.full_night_ids, @n1.id, "an oversubscribed night still counts as full"
  end

  test "a golfer_trip rejects a bed from another trip" do
    other_trip = @club.trips.create!(name: "Other")
    other_bed = other_trip.houses.create!(name: "H").bedrooms.create!(name: "B").beds.create!(description: "X", capacity: 1, rank: 1)
    gt = register(make_golfer, nights: [ @n1 ])

    assert_not gt.update(bed: other_bed)
    assert_includes gt.errors[:bed], "belongs to a different trip"
  end
end
