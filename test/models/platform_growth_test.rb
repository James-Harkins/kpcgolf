require "test_helper"

# PlatformGrowth buckets real accounts, clubs, and signups by month for the operator's
# growth page. These tests pin the bucketing, the cumulative running total (including a
# pre-window baseline), and the .real-scoping that keeps demo data out.
class PlatformGrowthTest < ActiveSupport::TestCase
  def setup
    @today = Date.new(2026, 12, 15)
    @pw = "longenoughpass1"
  end

  def account_at(time, email:)
    Account.create!(first_name: "A", email: email, password: @pw).tap do |a|
      a.update_column(:created_at, time)
    end
  end

  def report(months: 12)
    PlatformGrowth.new(months: months, today: @today)
  end

  test "builds one bucket per month, oldest first, ending on the current month" do
    b = report.buckets
    assert_equal 12, b.size
    assert_equal Date.new(2026, 1, 1), b.first.starts_on
    assert_equal Date.new(2026, 12, 1), b.last.starts_on
    assert_equal "Jan 2026", b.first.label
    assert_equal "Dec 2026", b.last.label
  end

  test "counts new real accounts in the month they were created" do
    account_at(Time.utc(2026, 11, 10, 12), email: "nov@example.com")
    account_at(Time.utc(2026, 12, 2, 12), email: "dec1@example.com")
    account_at(Time.utc(2026, 12, 20, 12), email: "dec2@example.com")

    by_month = report.buckets.index_by(&:label)
    assert_equal 1, by_month["Nov 2026"].emails
    assert_equal 2, by_month["Dec 2026"].emails
    assert_equal 0, by_month["Oct 2026"].emails
  end

  test "cumulative emails run forward and include accounts created before the window" do
    account_at(Time.utc(2025, 6, 1, 12), email: "old@example.com") # before the 2026 window
    account_at(Time.utc(2026, 1, 5, 12), email: "jan@example.com")
    account_at(Time.utc(2026, 2, 5, 12), email: "feb@example.com")

    by_month = report.buckets.index_by(&:label)
    assert_equal 2, by_month["Jan 2026"].cumulative_emails  # baseline 1 + January's 1
    assert_equal 3, by_month["Feb 2026"].cumulative_emails
    assert_equal 3, by_month["Dec 2026"].cumulative_emails  # carries forward with no new ones
    assert_equal 3, report.total_emails
    assert_equal 2, report.emails_added                     # only the two inside the window
  end

  test "reserved-domain accounts, clubs, and signups are excluded" do
    demo_club = Club.create!(name: "Demo Club")
    demo_owner = account_at(Time.utc(2026, 12, 3, 12), email: "boss@dimeo.test")
    demo_golfer = Golfer.create!(account: demo_owner, club: demo_club, role: :owner)
    demo_trip = demo_club.trips.create!(name: "Demo Trip", active: true)
    GolferTrip.create!(golfer: demo_golfer, trip: demo_trip, cost: 100)

    real_club = Club.create!(name: "North Jersey")
    real_club.update_column(:created_at, Time.utc(2026, 12, 4, 12))
    real_owner = account_at(Time.utc(2026, 12, 4, 12), email: "tony@example.com")
    Golfer.create!(account: real_owner, club: real_club, role: :owner)
    real_member = account_at(Time.utc(2026, 12, 5, 12), email: "paulie@example.com")
    rg = Golfer.create!(account: real_member, club: real_club, role: :default)
    real_trip = real_club.trips.create!(name: "Pebble 2026", active: true)
    GolferTrip.create!(golfer: rg, trip: real_trip, cost: 300)

    dec = report.buckets.index_by(&:label)["Dec 2026"]
    assert_equal 2, dec.emails    # tony + paulie, not boss@dimeo.test
    assert_equal 1, dec.clubs     # North Jersey only
    assert_equal 1, dec.signups   # the real signup only
  end
end
