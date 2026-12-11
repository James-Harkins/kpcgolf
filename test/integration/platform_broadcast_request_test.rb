require "test_helper"

# The operator (platform-wide) broadcast request surface: gated like the rest of /platform,
# recipients deduped by person and .real-scoped, "everyone" confirmation-gated, and individual
# ids honored only when that audience is active (so switching audiences can't double-send).
class PlatformBroadcastRequestTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @pw = "longenoughpass1"
    @operator = Account.create!(first_name: "Op", email: "operator@kpc.golf", password: @pw)

    # Real club A: owner, admin, default (real domains so the platform includes them).
    @club_a = Club.create!(name: "North Jersey")
    @tony   = acct("tony@example.com")
    Golfer.create!(account: @tony, club: @club_a, role: :owner)
    @paulie = acct("paulie@example.com")
    Golfer.create!(account: @paulie, club: @club_a, role: :admin)
    @chris  = acct("chris@example.com")
    Golfer.create!(account: @chris, club: @club_a, role: :default)

    # Real club B: a second owner, plus Paulie again (multi-club -> deduped to one person).
    @club_b  = Club.create!(name: "New York")
    @carmine = acct("carmine@example.com")
    Golfer.create!(account: @carmine, club: @club_b, role: :owner)
    Golfer.create!(account: @paulie, club: @club_b, role: :default)

    # A demo club (reserved-domain owner): stays out of every audience.
    @demo = Club.create!(name: "Demo Crew")
    @demo_owner = acct("boss@dimeo.test")
    Golfer.create!(account: @demo_owner, club: @demo, role: :owner)
  end

  def acct(email)
    Account.create!(first_name: email.split("@").first.titleize, email: email, password: @pw)
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  def last_recipient_ids
    enqueued_jobs.find { |j| j[:job] == PlatformBroadcastJob }[:args][0]
  end

  # --- The gate ---

  test "the operator reaches the compose form" do
    login(@operator)
    get new_platform_broadcast_path
    assert_response :success
    assert_match "Broadcast", response.body
  end

  test "a logged-out visitor gets a 404, not the form" do
    get new_platform_broadcast_path
    assert_response :not_found
  end

  test "a logged-in non-operator cannot see or send a broadcast" do
    login(@tony)
    get new_platform_broadcast_path
    assert_response :not_found

    assert_no_enqueued_jobs only: PlatformBroadcastJob do
      post platform_broadcast_path, params: { audience: "everyone", confirm_everyone: "1", subject: "Hi", body: "B" }
    end
    assert_response :not_found
  end

  # --- Audiences ---

  test "everyone reaches every real person once, demo excluded, then redirects" do
    login(@operator)
    assert_enqueued_jobs 1, only: PlatformBroadcastJob do
      post platform_broadcast_path, params: { audience: "everyone", confirm_everyone: "1", subject: "News", body: "Body." }
    end
    assert_redirected_to platform_root_path
    assert_equal [ @tony, @paulie, @chris, @carmine ].map(&:id).sort, last_recipient_ids.sort
  end

  test "everyone without the confirmation is refused and sends nothing" do
    login(@operator)
    assert_no_enqueued_jobs only: PlatformBroadcastJob do
      post platform_broadcast_path, params: { audience: "everyone", subject: "News", body: "Body." }
    end
    assert_response :unprocessable_entity
  end

  test "owners reaches only owning accounts" do
    login(@operator)
    post platform_broadcast_path, params: { audience: "owners", subject: "S", body: "B" }
    assert_equal [ @tony, @carmine ].map(&:id).sort, last_recipient_ids.sort
  end

  test "admins reaches owner-or-admin accounts" do
    login(@operator)
    post platform_broadcast_path, params: { audience: "admins", subject: "S", body: "B" }
    assert_equal [ @tony, @carmine, @paulie ].map(&:id).sort, last_recipient_ids.sort
  end

  test "a specific club reaches that club's real members only" do
    login(@operator)
    post platform_broadcast_path, params: { audience: "club", club_id: @club_a.id, subject: "S", body: "B" }
    assert_equal [ @tony, @paulie, @chris ].map(&:id).sort, last_recipient_ids.sort
  end

  test "individual reaches only the checked people" do
    login(@operator)
    post platform_broadcast_path, params: { audience: "individual", individual_ids: [ @tony.id, @chris.id ], subject: "S", body: "B" }
    assert_equal [ @tony, @chris ].map(&:id).sort, last_recipient_ids.sort
  end

  # --- Defense in depth ---

  test "switching to a broad audience ignores leftover individual ids (no double-send)" do
    login(@operator)
    post platform_broadcast_path, params: {
      audience: "owners", individual_ids: [ @chris.id, @paulie.id ], subject: "S", body: "B"
    }
    # Exactly the owners, with no stray individuals appended.
    assert_equal [ @tony, @carmine ].map(&:id).sort, last_recipient_ids.sort
  end

  test "a reserved-domain account can't be smuggled in through the individual list" do
    login(@operator)
    post platform_broadcast_path, params: {
      audience: "individual", individual_ids: [ @tony.id, @demo_owner.id ], subject: "S", body: "B"
    }
    assert_equal [ @tony.id ], last_recipient_ids
  end
end
