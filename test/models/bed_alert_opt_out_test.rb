require "test_helper"

class BedAlertOptOutTest < ActiveSupport::TestCase
  setup do
    @club = Club.create!(name: "North Jersey")
    @golfer = Golfer.create!(account: Account.create!(first_name: "Chris", email: "chris@nj.test", password: "longenoughpass1"), club: @club, role: :default)
    @trip = @club.trips.create!(name: "Myrtle 2026")
  end

  test "a round-trip token resolves to the same golfer and trip" do
    token = BedAlertOptOut.token_for(@golfer, @trip)
    assert_equal [ @golfer, @trip ], BedAlertOptOut.parties_for(token)
  end

  test "a tampered token resolves to nil" do
    token = BedAlertOptOut.token_for(@golfer, @trip)
    assert_nil BedAlertOptOut.parties_for("#{token}x")
  end

  test "a token whose golfer and trip are in different clubs is rejected" do
    other_club = Club.create!(name: "New York")
    other_trip = other_club.trips.create!(name: "Hamptons 2026")
    token = BedAlertOptOut.verifier.generate([ @golfer.id, other_trip.id ])
    assert_nil BedAlertOptOut.parties_for(token)
  end

  test "a golfer can opt out of a trip only once" do
    BedAlertOptOut.create!(golfer: @golfer, trip: @trip)
    dup = BedAlertOptOut.new(golfer: @golfer, trip: @trip)
    assert_not dup.valid?
  end
end
