require "test_helper"

# The platform operator grants/removes no-charge comps for any club. Gated to
# PLATFORM_ADMIN_EMAILS (test env = operator@kpc.golf); everyone else gets a 404.
class PlatformUnlocksTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @operator = Account.create!(first_name: "Op", email: "operator@kpc.golf", password: @pw)
    @club = Club.create!(name: "North Jersey")
    @owner = Golfer.create!(account: Account.create!(first_name: "Tony", email: "tony@dimeo.test", password: @pw), club: @club, role: :owner)
    @trip = @club.trips.create!(name: "Scottsdale 2027")
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "operator comps a per-trip feature" do
    login(@operator)
    assert_difference -> { @trip.trip_unlocks.count }, 1 do
      post platform_club_unlocks_path(@club), params: { feature: "beds", trip_id: @trip.id }
    end
    assert @trip.trip_unlocks.find_by(feature: "beds").comped
    assert_redirected_to platform_club_path(@club)
  end

  test "operator comps club-level history without a trip" do
    login(@operator)
    assert_difference -> { @club.club_unlocks.count }, 1 do
      post platform_club_unlocks_path(@club), params: { feature: "history" }
    end
    assert @club.club_unlocks.exists?(feature: "history", comped: true)
  end

  test "operator comps the whole bundle for a trip" do
    login(@operator)
    post platform_club_unlocks_path(@club), params: { bundle: 1, trip_id: @trip.id }
    assert_equal Trip::PER_TRIP_FEATURES.sort, @trip.trip_unlocks.pluck(:feature).sort
    assert @club.club_unlocks.exists?(feature: "history")
  end

  test "removing a bundle clears comped unlocks but leaves a paid one intact" do
    login(@operator)
    @trip.trip_unlocks.create!(feature: "beds", comped: true, price_cents: 0)
    @trip.trip_unlocks.create!(feature: "tournament", comped: false, price_cents: 1900)

    delete platform_club_unlocks_path(@club), params: { bundle: 1, trip_id: @trip.id }
    assert_not @trip.trip_unlocks.exists?(feature: "beds"), "the comp is removed"
    assert @trip.trip_unlocks.exists?(feature: "tournament"), "the paid unlock is left alone"
  end

  test "a club owner cannot reach the comp endpoint" do
    login(@owner.account)
    assert_no_difference -> { @trip.trip_unlocks.count } do
      post platform_club_unlocks_path(@club), params: { feature: "beds", trip_id: @trip.id }
    end
    assert_response :not_found
  end

  test "a logged-out visitor cannot reach the comp endpoint" do
    assert_no_difference -> { @trip.trip_unlocks.count } do
      post platform_club_unlocks_path(@club), params: { feature: "beds", trip_id: @trip.id }
    end
    assert_response :not_found
  end
end
