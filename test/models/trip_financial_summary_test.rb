require "test_helper"

class TripFinancialSummaryTest < ActiveSupport::TestCase
  setup do
    @club = Club.create!(name: "C")
    @owner = make_golfer("owner", :owner)
    @admin = make_golfer("admin", :admin)
    @club.update!(treasurer: @owner)

    @trip = @club.trips.create!(name: "T")
    night = @trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    2.times do |i|
      g = make_golfer("g#{i}", :default)
      GolferTrip.create!(golfer: g, trip: @trip, cost: 300, is_full_trip: true)
      g.golfer_nights.create!(night: night)
    end
    @trip.expenses.create!(golfer: @owner, description: "House", amount: 900)
  end

  test "capture freezes the current financial figures" do
    @trip.capture_financial_summary!
    s = @trip.trip_financial_summary
    assert_equal 600, s.total_revenue       # 2 x 300
    assert_equal 900, s.total_expenses
    assert_equal(-300, s.net)               # 600 - 900
    assert_equal 2, s.committee_count       # owner + admin
    assert_equal 2, s.registered_count
    assert_equal 2, s.attendee_count
  end

  test "complete! marks the trip done and captures a snapshot once" do
    assert_difference "TripFinancialSummary.count", 1 do
      @trip.complete!
    end
    assert @trip.reload.completed?

    assert_no_difference "TripFinancialSummary.count" do
      @trip.capture_financial_summary! # idempotent: updates in place
    end
  end

  private

  def make_golfer(local, role)
    acct = Account.create!(first_name: local, email: "#{local}@example.com", password: "longenoughpass1")
    Golfer.create!(account: acct, club: @club, role: role, nickname: local)
  end
end
