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

  test "demo clubs and reserved-domain data stay out of the platform views" do
    demo = Club.create!(name: "Demo Club")
    demo_owner = Account.create!(first_name: "Demo", email: "boss@dimeo.test", password: @pw)
    Golfer.create!(account: demo_owner, club: demo, role: :owner)
    demo.trips.create!(name: "Demo Trip", active: true)
    ConciergeInquiry.create!(name: "Fake Lead", email: "fake@dimeo.test", message: "demo")
    ConciergeInquiry.create!(name: "Real Lead", email: "real@example.com", message: "real")

    login(@operator)
    get platform_root_path
    assert_response :success
    # Only the real club (North Jersey) and real accounts (operator, tony, paulie) are counted.
    assert_select ".subcard", text: /Clubs\s*1/m
    assert_select ".subcard", text: /Emails captured\s*3/m
    assert_no_match "Demo Club", response.body
    assert_no_match "boss@dimeo.test", response.body

    get platform_concierge_inquiries_path
    assert_match "Real Lead", response.body
    assert_no_match "Fake Lead", response.body

    get platform_accounts_export_path
    assert_no_match "boss@dimeo.test", response.body
    assert_match "tony@example.com", response.body

    get platform_club_path(demo)
    assert_response :not_found
  end

  # --- Clubs table (Task B) ---

  test "the clubs table lists every club with its owner and dollars" do
    login(@operator)
    get platform_root_path
    assert_select "table tbody tr", minimum: 1
    assert_match "North Jersey", response.body
    assert_match "tony@example.com", response.body     # owner email
    assert_match "Pebble 2026", response.body          # active trip name
    assert_match "$300", response.body                 # projected revenue
  end

  test "clubs are ordered by activity, most signups first" do
    # A busier club with more signups should sort above the setup club (1 signup).
    busy = Club.create!(name: "Busy Club")
    bacct = Account.create!(first_name: "Boss", email: "boss@example.com", password: @pw)
    Golfer.create!(account: bacct, club: busy, role: :owner)
    btrip = busy.trips.create!(name: "Busy Trip", active: true)
    3.times do |i|
      a = Account.create!(first_name: "M#{i}", email: "m#{i}@example.com", password: @pw)
      g = Golfer.create!(account: a, club: busy, role: :default)
      GolferTrip.create!(golfer: g, trip: btrip, cost: 100)
    end

    login(@operator)
    get platform_root_path
    assert_operator response.body.index("Busy Club"), :<, response.body.index("North Jersey")
  end

  test "the clubs table query count does not grow per club (no N+1)" do
    login(@operator)
    get platform_root_path # warm anything lazy
    base = count_queries { get platform_root_path }

    5.times do |i|
      c = Club.create!(name: "Filler #{i}")
      a = Account.create!(first_name: "F#{i}", email: "f#{i}@example.com", password: @pw)
      g = Golfer.create!(account: a, club: c, role: :owner)
      t = c.trips.create!(name: "T#{i}", active: true)
      GolferTrip.create!(golfer: g, trip: t, cost: 50)
    end

    grown = count_queries { get platform_root_path }
    assert_equal base, grown, "added clubs should not add queries; the clubs table preloads its tree"
  end

  # --- Concierge inquiries (Task C) ---

  test "the concierge leads page lists inquiries newest first" do
    old = ConciergeInquiry.create!(name: "Early Bird", email: "early@example.com", message: "First", created_at: 2.days.ago)
    recent = ConciergeInquiry.create!(name: "Late Comer", email: "late@example.com", group_size: "30", message: "Latest")

    login(@operator)
    get platform_concierge_inquiries_path
    assert_response :success
    assert_match "Early Bird", response.body
    assert_match "Late Comer", response.body
    assert_match "30 golfers", response.body
    assert_operator response.body.index(recent.name), :<, response.body.index(old.name)
  end

  test "a non-allowlisted account cannot see concierge leads" do
    ConciergeInquiry.create!(name: "Lead", email: "lead@example.com", message: "Hi")
    login(@owner_acct)
    get platform_concierge_inquiries_path
    assert_response :not_found
  end

  test "the overview links to concierge leads with a count" do
    ConciergeInquiry.create!(name: "Lead", email: "lead@example.com", message: "Hi")
    login(@operator)
    get platform_root_path
    assert_select "a[href=?]", platform_concierge_inquiries_path
  end

  test "the overview shows how many concierge leads are still open" do
    ConciergeInquiry.create!(name: "A", email: "a@example.com", message: "Hi", status: "new")
    ConciergeInquiry.create!(name: "B", email: "b@example.com", message: "Hi", status: "contacted")
    ConciergeInquiry.create!(name: "C", email: "c@example.com", message: "Hi", status: "won")
    login(@operator)
    get platform_root_path
    assert_select "a[href=?]", platform_concierge_inquiries_path, text: /2 open/
  end

  # --- Concierge pipeline: operator actions ---

  test "the operator can move a lead through the pipeline and save notes" do
    lead = ConciergeInquiry.create!(name: "Phil", email: "phil@example.com", message: "Run it?")
    login(@operator)

    patch platform_concierge_inquiry_path(lead),
      params: { concierge_inquiry: { status: "contacted", notes: "Called 12/8, wants late April." } }
    assert_redirected_to platform_concierge_inquiries_path

    lead.reload
    assert lead.stage_contacted?
    assert_equal "Called 12/8, wants late April.", lead.notes
    assert_in_delta Time.current, lead.status_changed_at, 5
  end

  test "a non-allowlisted account cannot update a lead" do
    lead = ConciergeInquiry.create!(name: "Phil", email: "phil@example.com", message: "Run it?")
    login(@owner_acct)

    patch platform_concierge_inquiry_path(lead), params: { concierge_inquiry: { status: "won" } }
    assert_response :not_found
    assert lead.reload.stage_new?
  end

  test "a reserved-domain test lead cannot be updated through the platform" do
    test_lead = ConciergeInquiry.create!(name: "Fake", email: "fake@dimeo.test", message: "demo")
    login(@operator)

    patch platform_concierge_inquiry_path(test_lead), params: { concierge_inquiry: { status: "won" } }
    assert_response :not_found
    assert test_lead.reload.stage_new?
  end

  test "an unknown stage is ignored but the notes edit still saves" do
    lead = ConciergeInquiry.create!(name: "Phil", email: "phil@example.com", message: "Run it?", status: "contacted")
    login(@operator)

    patch platform_concierge_inquiry_path(lead),
      params: { concierge_inquiry: { status: "bogus", notes: "note kept" } }
    assert_redirected_to platform_concierge_inquiries_path

    lead.reload
    assert lead.stage_contacted?
    assert_equal "note kept", lead.notes
  end

  # --- Email-list CSV export (Task D) ---

  test "the operator can export all account emails as CSV" do
    login(@operator)
    get platform_accounts_export_path(format: :csv)
    assert_response :success
    assert_equal "text/csv", response.media_type
    assert_match "First name,Last name,Email,Clubs,Joined", response.body
    assert_match "operator@kpc.golf", response.body
    assert_match "tony@example.com", response.body
    assert_match "paulie@example.com", response.body
    assert_match "North Jersey", response.body # clubs column
  end

  test "the export can be scoped to a single club" do
    other = Club.create!(name: "New York")
    oacct = Account.create!(first_name: "Carmine", email: "carmine@example.com", password: @pw)
    Golfer.create!(account: oacct, club: other, role: :owner)

    login(@operator)
    get platform_accounts_export_path(club_id: @club.id, format: :csv)
    assert_response :success
    assert_match "tony@example.com", response.body     # in @club
    assert_match "paulie@example.com", response.body   # in @club
    assert_no_match(/carmine@example.com/, response.body) # not in @club
    assert_no_match(/operator@kpc.golf/, response.body)   # operator has no membership
  end

  test "a non-allowlisted account cannot export the email list" do
    login(@owner_acct)
    get platform_accounts_export_path(format: :csv)
    assert_response :not_found
  end

  test "the overview links to the email-list page" do
    login(@operator)
    get platform_root_path
    assert_select "a[href=?]", platform_growth_path, text: "Email list"
  end

  # --- Email-list growth page (Item 5) ---

  test "the growth page renders charts, the figures table, and the segment downloads" do
    login(@operator)
    get platform_growth_path
    assert_response :success
    assert_match "Email list", response.body
    assert_match "Growth over time", response.body
    assert_select "svg[role=img]", minimum: 2          # the two charts
    assert_select "table caption", text: /Monthly growth figures/
    # every segment download is offered
    assert_select "a[href=?]", platform_accounts_export_path(format: :csv)
    assert_select "a[href=?]", platform_accounts_export_path(segment: "owners", format: :csv)
    assert_select "a[href=?]", platform_accounts_export_path(segment: "members", format: :csv)
    assert_select "a[href=?]", platform_accounts_export_path(segment: "concierge", format: :csv)
  end

  test "the growth page is gated to the operator" do
    login(@owner_acct)
    get platform_growth_path
    assert_response :not_found
  end

  # --- Segmented CSV export (Item 5) ---

  test "the owners segment exports only club owners, deduped and real" do
    demo = Club.create!(name: "Demo Club")
    Golfer.create!(account: Account.create!(first_name: "Demo", email: "boss@dimeo.test", password: @pw), club: demo, role: :owner)

    login(@operator)
    get platform_accounts_export_path(segment: "owners", format: :csv)
    assert_response :success
    assert_match "tony@example.com", response.body        # owner of a real club
    assert_no_match(/paulie@example.com/, response.body)  # a default member, not an owner
    assert_no_match(/operator@kpc.golf/, response.body)   # no membership at all
    assert_no_match(/boss@dimeo.test/, response.body)     # demo owner, hidden
  end

  test "the members segment exports every real club member, deduped" do
    login(@operator)
    get platform_accounts_export_path(segment: "members", format: :csv)
    assert_response :success
    assert_match "First name,Last name,Email,Clubs,Joined", response.body
    assert_match "tony@example.com", response.body
    assert_match "paulie@example.com", response.body
    assert_no_match(/operator@kpc.golf/, response.body)   # operator belongs to no club
  end

  test "the concierge segment exports real leads with the pipeline columns" do
    ConciergeInquiry.create!(name: "Real Lead", email: "lead@example.com", group_size: "12 golfers", message: "run it")
    ConciergeInquiry.create!(name: "Fake Lead", email: "fake@dimeo.test", message: "demo")

    login(@operator)
    get platform_accounts_export_path(segment: "concierge", format: :csv)
    assert_response :success
    assert_equal "text/csv", response.media_type
    assert_match "Name,Email,Group size,Status,Came in", response.body
    assert_match "Real Lead", response.body
    assert_match "lead@example.com", response.body
    assert_match "12 golfers", response.body
    assert_match "new", response.body                     # default pipeline status
    assert_no_match(/Fake Lead/, response.body)           # reserved-domain lead, hidden
  end

  test "an unknown segment falls back to the full list" do
    login(@operator)
    get platform_accounts_export_path(segment: "bogus", format: :csv)
    assert_response :success
    assert_match "operator@kpc.golf", response.body       # the full-list export includes the operator
  end

  test "a non-allowlisted account cannot reach any export segment" do
    login(@owner_acct)
    get platform_accounts_export_path(segment: "owners", format: :csv)
    assert_response :not_found
  end

  # --- Club drill-down (Task E) ---

  test "the drill-down shows a club's members, trips, and finances" do
    Payment.create!(golfer_trip: GolferTrip.find_by(golfer: @member, trip: @trip), amount: 100)

    login(@operator)
    get platform_club_path(@club)
    assert_response :success
    assert_match "North Jersey", response.body
    assert_match @owner.email, response.body       # members
    assert_match "Paulie", response.body
    assert_match "Pebble 2026", response.body       # trips
    assert_match "$300", response.body              # projected
    assert_match "$100", response.body              # collected
  end

  test "the drill-down is reachable by slug from the clubs table" do
    login(@operator)
    get platform_root_path
    assert_select "a[href=?]", platform_club_path(@club)
  end

  test "a non-allowlisted account cannot drill into a club" do
    login(@owner_acct)
    get platform_club_path(@club)
    assert_response :not_found
  end

  test "an unknown club slug is a 404" do
    login(@operator)
    get "/platform/clubs/does-not-exist"
    assert_response :not_found
  end

  private

  def count_queries
    count = 0
    counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:sql] =~ /\A\s*(BEGIN|COMMIT|ROLLBACK)/i }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { yield }
    count
  end
end
