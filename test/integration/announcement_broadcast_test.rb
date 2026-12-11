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

  test "an admin can broadcast to only a trip's registered golfers" do
    trip = @club.trips.create!(name: "Myrtle 2026")
    trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    trip.activate!
    registered = Golfer.create!(account: Account.create!(first_name: "Paulie", email: "paulie@nj.test", password: @pw), club: @club, role: :default)
    GolferTrip.create!(golfer: registered, trip: trip, cost: 100, balance: 100)
    login(@owner.account)

    post club_announcements_path(@club), params: { subject: "Trip", body: "Body.", recipients: "trip_#{trip.id}" }
    enqueued = enqueued_jobs.find { |j| j[:args].first == "announcement" }
    assert_equal [ registered.id ], enqueued[:args][1] # not @owner/@member, who aren't registered
  end

  test "a forged trip id falls back to the whole club, never another club" do
    other_trip = @other_club.trips.create!(name: "NY")
    other_trip.activate!
    login(@owner.account)

    post club_announcements_path(@club), params: { subject: "Hi", body: "B", recipients: "trip_#{other_trip.id}" }
    recipient_ids = enqueued_jobs.find { |j| j[:args].first == "announcement" }[:args][1]
    assert_equal [ @owner.id, @member.id ].sort, recipient_ids.sort
    assert_not_includes recipient_ids, @other_owner.id
  end

  test "broadcasting to a trip with no registrations is rejected" do
    trip = @club.trips.create!(name: "Empty 2026")
    trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    trip.activate!
    login(@owner.account)

    assert_no_enqueued_jobs only: BulkMailJob do
      post club_announcements_path(@club), params: { subject: "Hi", body: "B", recipients: "trip_#{trip.id}" }
    end
    assert_response :unprocessable_entity
  end

  test "the compose form offers a recipient dropdown when a trip is active" do
    trip = @club.trips.create!(name: "Myrtle 2026")
    trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    trip.activate!
    login(@owner.account)

    get new_club_announcement_path(@club)
    assert_select "select[name=recipients]"
    assert_select "option[value=?]", "trip_#{trip.id}"
  end

  test "a default golfer cannot broadcast" do
    login(@member.account)
    assert_no_enqueued_jobs only: BulkMailJob do
      post club_announcements_path(@club), params: { subject: "Hi", body: "Body." }
    end
    assert_redirected_to club_dashboard_path(@club)
  end

  test "a non-owner admin cannot broadcast" do
    admin = Golfer.create!(account: Account.create!(first_name: "Paulie", email: "paulie@nj.test", password: @pw), club: @club, role: :admin)
    login(admin.account)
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

  # --- Individual golfer selection (within this club only) ---

  test "an owner can message just the golfers they pick" do
    login(@owner.account)
    post club_announcements_path(@club), params: {
      subject: "Hi", body: "B", recipients: "individual", individual_ids: [ @member.id ]
    }
    recipient_ids = enqueued_jobs.find { |j| j[:args].first == "announcement" }[:args][1]
    assert_equal [ @member.id ], recipient_ids
  end

  test "a forged golfer id from another club is dropped from an individual send" do
    login(@owner.account)
    post club_announcements_path(@club), params: {
      subject: "Hi", body: "B", recipients: "individual", individual_ids: [ @member.id, @other_owner.id ]
    }
    recipient_ids = enqueued_jobs.find { |j| j[:args].first == "announcement" }[:args][1]
    assert_equal [ @member.id ], recipient_ids
    assert_not_includes recipient_ids, @other_owner.id
  end

  test "an individual send with no one picked is rejected without enqueuing" do
    login(@owner.account)
    assert_no_enqueued_jobs only: BulkMailJob do
      post club_announcements_path(@club), params: { subject: "Hi", body: "B", recipients: "individual", individual_ids: [] }
    end
    assert_response :unprocessable_entity
  end

  test "the compose form offers the individual picker scoped to this club's golfers" do
    login(@owner.account)
    get new_club_announcement_path(@club)
    assert_select "[data-controller='recipient-picker']"
    assert_select "select[name=recipients] option[value=individual]"
    assert_select "[data-recipient-picker-target='individualBlock']"
    assert_select "input[type=checkbox][name='individual_ids[]'][data-recipient-picker-target='person']", 2
    assert_select "input[name='individual_ids[]'][value=?]", @other_owner.id.to_s, count: 0
  end
end
