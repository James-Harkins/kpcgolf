require "test_helper"

# The platform-operator superuser dashboard: a cross-tenant, read-only view gated by the
# PLATFORM_ADMIN_EMAILS allowlist (test env = "operator@kpc.golf"), not a club role.
class PlatformDashboardTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    # The one allowlisted operator (James, in prod).
    @operator = Account.create!(first_name: "Op", email: "operator@kpc.golf", password: @pw)

    # A real club with a couple of members, a trip, and a signup.
    @club = Club.create!(name: "North Jersey")
    @owner_acct = Account.create!(first_name: "Tony", email: "tony@example.com", password: @pw)
    @owner = Golfer.create!(account: @owner_acct, club: @club, role: :owner)
    @member_acct = Account.create!(first_name: "Paulie", email: "paulie@example.com", password: @pw)
    @member = Golfer.create!(account: @member_acct, club: @club, role: :default)

    @trip = @club.trips.create!(name: "Pebble 2026", active: true)
    GolferTrip.create!(golfer: @member, trip: @trip, cost: 300)
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  # --- The gate ---

  test "an allowlisted account reaches the dashboard" do
    login(@operator)
    get platform_root_path
    assert_response :success
    assert_match "Operator dashboard", response.body
  end

  test "a logged-in non-allowlisted account gets a 404" do
    login(@owner_acct)
    get platform_root_path
    assert_response :not_found
  end

  test "a logged-out visitor gets a 404, not a login redirect" do
    get platform_root_path
    assert_response :not_found
  end

  # --- Header link ---

  test "the Platform nav link shows only for an allowlisted account" do
    login(@operator)
    get root_path
    assert_select "a[href=?]", platform_root_path, text: "Platform"
  end

  test "a normal account never sees the Platform nav link" do
    login(@owner_acct)
    get root_path
    assert_select "a[href=?]", platform_root_path, count: 0
  end

  # --- Overview counts (Task A) ---

  test "the overview reports top-line counts across all tenants" do
    other = Club.create!(name: "New York")
    ny_acct = Account.create!(first_name: "Carmine", email: "carmine@example.com", password: @pw)
    Golfer.create!(account: ny_acct, club: other, role: :owner)
    other.trips.create!(name: "Bandon 2026", completed: true)

    login(@operator)
    get platform_root_path
    assert_response :success

    # 2 clubs; 5 accounts (operator, tony, paulie, carmine) -> wait, that's 4; keep it honest.
    assert_select ".subcard", text: /Clubs\s*2/m
    assert_select ".subcard", text: /Emails captured\s*4/m
    assert_select ".subcard", text: /Memberships\s*3/m
    assert_select ".subcard", text: /Trips\s*2/m
    assert_select ".subcard", text: /Signups\s*1/m
  end
end
