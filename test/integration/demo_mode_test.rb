require "test_helper"

# The public read-only demo: /demo flags a read-only session WITHOUT signing anyone in, so the
# visitor browses the demo club anonymously (resolved as its owner for role-gated pages). Every
# write is blocked, the cross-tenant platform surface stays hidden, and the flag drops the moment
# the visitor leaves the demo club.
class DemoModeTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @pw = "longenoughpass1"
    # A unique name (hence slug) so this test's demo club can't collide with a "North Jersey"
    # created by any other test, then pin DEMO_CLUB_SLUG to it so DemoController finds exactly it.
    @club = Club.create!(name: "Demo Club #{SecureRandom.hex(4)}")
    # The owner's email is on the test platform allowlist on purpose, to prove a demo session is
    # denied the operator dashboard even when the demo owner would otherwise be an operator.
    @owner = Golfer.create!(account: Account.create!(first_name: "Tony", email: "operator@kpc.golf", password: @pw),
                            club: @club, role: :owner)
    @prev_demo_slug = ENV["DEMO_CLUB_SLUG"]
    ENV["DEMO_CLUB_SLUG"] = @club.slug
  end

  teardown do
    ENV["DEMO_CLUB_SLUG"] = @prev_demo_slug
  end

  test "GET /demo starts a read-only session without signing anyone in" do
    get demo_path
    assert_redirected_to club_dashboard_path(@club, demo_tour: 1)
    follow_redirect!
    assert_response :success
    assert_match(/read-only/i, response.body)        # the persistent demo banner
    assert_match(/Start your club/i, response.body)   # the logged-out conversion CTA
    assert_no_match(/Sign out/i, response.body)       # nobody is signed in
    assert_no_match(@owner.account.email, response.body) # not impersonating the owner
  end

  test "a role-gated admin page is readable in the demo (resolved as the owner)" do
    get demo_path
    get club_finances_path(@club)
    assert_response :success
  end

  test "the demo flag drops once the visitor leaves the demo club" do
    get demo_path
    get root_path
    assert_response :success
    assert_no_match(/read-only/i, response.body) # the demo banner does not follow them home
  end

  test "the demo falls back gracefully when the club is absent" do
    @club.golfers.delete_all
    @club.destroy
    get demo_path
    assert_redirected_to root_path
  end

  test "writes are blocked in a demo session" do
    get demo_path
    assert_no_difference -> { @club.courses.count } do
      post club_courses_path(@club), params: { course: { name: "Sneaky Links", region: "VA" } }
    end
    assert_response :see_other
    assert_redirected_to root_path
  end

  test "a demo visitor cannot send a broadcast" do
    get demo_path
    # The demo resolves current_golfer to the owner, so the broadcast form's own require_owner
    # gate passes; block_demo_writes must still bounce the POST so no mail is ever enqueued.
    assert_no_enqueued_jobs do
      post club_announcements_path(@club), params: { subject: "Hi", body: "Everyone", recipients: "all" }
    end
    assert_response :see_other
    assert_redirected_to root_path
  end

  test "signing out of the demo is allowed" do
    get demo_path
    delete logout_path
    assert_redirected_to root_path
    get platform_root_path # no longer a demo session, but not allowlisted either
    assert_response :not_found
  end

  test "the platform surface is hidden from a demo session even when the owner is allowlisted" do
    get demo_path
    get platform_root_path
    assert_response :not_found
  end

  test "a normal (non-demo) login leaves writes enabled" do
    post login_path, params: { email: @owner.account.email, password: @pw }
    assert_difference -> { @club.courses.count }, 1 do
      post club_courses_path(@club), params: { course: { name: "Honey Bee Golf Club", region: "VA" } }
    end
  end

  test "a normal allowlisted login still reaches the platform" do
    post login_path, params: { email: @owner.account.email, password: @pw }
    get platform_root_path
    assert_response :success
  end
end
