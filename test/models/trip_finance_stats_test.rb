require "test_helper"

class TripFinanceStatsTest < ActiveSupport::TestCase
  setup do
    @club = Club.create!(name: "C")
    @trip = @club.trips.create!(name: "T", deposit_due_date: Date.new(2026, 5, 20))
    @nights = (1..3).map { |d| @trip.nights.create!(stay_on: Date.new(2026, 6, d), cost: 100) }

    @owner = make_golfer("owner", :owner)
    GolferTrip.create!(golfer: @owner, trip: @trip, cost: 0, is_paid: true) # free, excluded from stats

    @a = make_golfer("a", :default)
    @b = make_golfer("b", :default)
    # A: full trip, all 3 nights, cost 300. B: 2 nights, not full, cost 200.
    @gt_a = GolferTrip.create!(golfer: @a, trip: @trip, cost: 300, balance: 300, is_full_trip: true)
    @nights.each { |n| @a.golfer_nights.create!(night: n) }
    @gt_b = GolferTrip.create!(golfer: @b, trip: @trip, cost: 200, balance: 200)
    @nights.first(2).each { |n| @b.golfer_nights.create!(night: n) }
  end

  test "registered_default_golfer_count excludes committee" do
    assert_equal 2, @trip.registered_default_golfer_count
  end

  test "total_projected_revenue sums all golfer_trip costs" do
    assert_equal 500, @trip.total_projected_revenue
  end

  test "total_man_nights nets the comped first night off full trips" do
    # A 3 nights + B 2 nights = 5, minus 1 full-trip comp = 4
    assert_equal 4, @trip.total_man_nights
  end

  test "projected and collected deposits respect the per-golfer cap" do
    assert_equal 250, @trip.projected_deposit_total # ceil(300/2) + ceil(200/2)
    @gt_a.payments.create!(amount: 150)
    @gt_b.payments.create!(amount: 50)
    @gt_a.recompute_balance!
    @gt_b.recompute_balance!
    assert_equal 200, @trip.collected_deposit_total # 150 (capped) + 50
  end

  test "attendance_calendar lists who's in the house and playing each night" do
    cal = @trip.attendance_calendar
    assert_equal 3, cal.size
    assert_equal [ @a.display_name, @b.display_name ].sort, cal.first[:house_list]
    assert_equal [ @a.display_name ].sort, cal.last[:house_list]
  end

  private

  def make_golfer(local, role)
    acct = Account.create!(first_name: local, email: "#{local}@example.com", password: "longenoughpass1")
    Golfer.create!(account: acct, club: @club, role: role, nickname: local)
  end
end
