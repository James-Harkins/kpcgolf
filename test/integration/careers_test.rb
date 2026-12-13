require "test_helper"

# The per-golfer career page: own is viewable by any role, anyone else's is admin/owner-only
# (matching the admin-only roster), and the lookup is club-scoped.
class CareersTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "North Jersey")
    @owner = Golfer.create!(account: acct("tony"), club: @club, role: :owner)
    @admin = Golfer.create!(account: acct("paulie"), club: @club, role: :admin)
    @me = Golfer.create!(account: acct("chris"), club: @club, role: :default, nickname: "Mooch")
    @other = Golfer.create!(account: acct("bobby"), club: @club, role: :default)

    trip = @club.trips.create!(name: "Pebble 2026", completed: true)
    round = trip.rounds.create!(plays_on: Date.new(2026, 6, 1), cost: 50)
    tourn = trip.rounds.create!(plays_on: Date.new(2026, 6, 2), is_tournament_round: true)
    @me.golfer_rounds.create!(round: round, score: 82)
    @me.golfer_rounds.create!(round: tourn, score: 75)
    night = trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 30)
    @me.golfer_nights.create!(night: night)
    TournamentAssignment.create!(trip: trip, golfer: @me, round: tourn,
                                 team: "A", matchup_group: 1, match_type: "2v2")
    TournamentMatchupResult.create!(round: tourn, matchup_group: 1, result: "A") # a win for team A
    gt = GolferTrip.create!(golfer: @me, trip: trip, cost: 100)
    gt.payments.create!(amount: 60)
    house = trip.houses.create!(name: "Lake House")
    bed = house.bedrooms.create!(name: "Master").beds.create!(description: "King", capacity: 1, rank: 1)
    gt.update!(bed: bed)

    @trip = trip
    photo = trip.trip_photos.new(golfer: @me, caption: "18th green")
    photo.image.attach(io: File.open(Rails.root.join("test/fixtures/files/sample.png")),
                       filename: "sample.png", content_type: "image/png")
    photo.save!
  end

  def acct(local)
    Account.create!(first_name: local.capitalize, email: "#{local}@example.com", password: @pw)
  end

  def login(golfer)
    post login_path, params: { email: golfer.account.email, password: @pw }
  end

  test "a golfer can view their own career" do
    login(@me)
    get career_club_member_path(@club, @me)
    assert_response :success
    assert_select "h1", text: "Mooch"
    assert_match "Low round", response.body
    assert_match "82", response.body           # a round score
    assert_match "Pebble 2026", response.body  # the trip section
    assert_match "Lake House", response.body   # the bed label
    assert_match "won", response.body          # the tournament outcome
    assert_match "100%", response.body         # career win rate (1 win of 1 decided matchup)
    assert_select "a[href=?]", club_trip_photos_path(@club, @trip), text: /View all trip photos/
    # On their own career, a golfer can upload a photo to any of their trips.
    assert_select "form[action=?] input[type=file]", club_trip_photos_path(@club, @trip)
  end

  test "the career page shows the whole trip's photos, not just the viewer's own" do
    # A photo uploaded by someone else on @me's trip must still appear on @me's career.
    other_photo = @trip.trip_photos.new(golfer: @owner, caption: "Owner's shot")
    other_photo.image.attach(io: File.open(Rails.root.join("test/fixtures/files/sample.png")),
                             filename: "sample.png", content_type: "image/png")
    other_photo.save!
    login(@me)
    get career_club_member_path(@club, @me)
    assert_select "a[href=?]", club_trip_photos_path(@club, @trip), text: /View all trip photos \(2\)/
  end

  test "an admin viewing another golfer's career gets no upload form" do
    login(@admin)
    get career_club_member_path(@club, @me)
    assert_response :success
    assert_select "input[type=file]", 0
  end

  test "a default golfer cannot view another golfer's career" do
    login(@me)
    get career_club_member_path(@club, @other)
    assert_redirected_to club_dashboard_path(@club)
    assert_equal "You can only view your own career.", flash[:alert]
  end

  test "an admin can view any golfer's career" do
    login(@admin)
    get career_club_member_path(@club, @me)
    assert_response :success
    assert_select "h1", text: "Mooch"
  end

  test "an owner can view any golfer's career" do
    login(@owner)
    get career_club_member_path(@club, @other)
    assert_response :success
  end

  test "a career in another club is a 404, never reachable through this club" do
    other_club = Club.create!(name: "Brooklyn")
    stranger = Golfer.create!(account: acct("johnny"), club: other_club, role: :default)
    login(@owner)
    get career_club_member_path(@club, stranger.id)
    assert_response :not_found
  end

  test "a logged-out visitor is sent to sign in" do
    get career_club_member_path(@club, @me)
    assert_redirected_to login_path
  end

  test "the dashboard links a golfer to their own career" do
    login(@me)
    get club_dashboard_path(@club)
    assert_select "a[href=?]", career_club_member_path(@club, @me), text: "My career"
  end

  test "the roster links each member to their career" do
    login(@admin)
    get club_members_path(@club)
    assert_select "a[href=?]", career_club_member_path(@club, @me), text: "View career"
  end
end
