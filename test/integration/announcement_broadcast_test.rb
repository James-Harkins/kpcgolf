require "test_helper"

class AnnouncementBroadcastTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "North Jersey")
    @owner = Golfer.create!(account: Account.create!(first_name: "Tony", email: "tony@nj.test", password: @pw), club: @club, role: :owner)
    @member = Golfer.create!(account: Account.create!(first_name: "Chris", email: "chris@nj.test", password: @pw), club: @club, role: :default)

    # A second club whose members must never receive this club's broadcast.
    @other_club = Club.create!(name: "New York")
    @other_owner = Golfer.create!(account: Account.create!(first_name: "Carmine", email: "carmine@ny.test", password: @pw), club: @other_club, role: :owner)
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "an admin broadcast enqueues one bulk job scoped to this club's golfers" do
    login(@owner.account)
    assert_enqueued_with(job: BulkMailJob, args: [ "announcement", [ @owner.id, @member.id ], "Hello", "The **trip** is on." ]) do
      post club_announcements_path(@club), params: { subject: "Hello", body: "The **trip** is on." }
    end
    assert_redirected_to club_dashboard_path(@club)
  end

  test "recipient ids never include another club's golfers" do
    login(@owner.account)
    post club_announcements_path(@club), params: { subject: "Hi", body: "Body." }
    enqueued = enqueued_jobs.find { |j| j[:args].first == "announcement" }
    recipient_ids = enqueued[:args][1]
    assert_not_includes recipient_ids, @other_owner.id
  end

  test "a default golfer cannot broadcast" do
    login(@member.account)
    assert_no_enqueued_jobs only: BulkMailJob do
      post club_announcements_path(@club), params: { subject: "Hi", body: "Body." }
    end
    assert_redirected_to club_dashboard_path(@club)
  end

  test "a blank subject or body is rejected without enqueuing" do
    login(@owner.account)
    assert_no_enqueued_jobs only: BulkMailJob do
      post club_announcements_path(@club), params: { subject: "", body: "Body." }
    end
    assert_response :unprocessable_entity
  end
end
