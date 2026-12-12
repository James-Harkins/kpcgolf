require "test_helper"

# ICS calendar export: a golfer downloads their OWN selected rounds and nights for a trip as a
# .ics file. Club-scoped; never another golfer's selections or another club's trip.
class TripCalendarTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "North Jersey")
    @owner = Golfer.create!(account: acct("tony"), club: @club, role: :owner)
    @me = Golfer.create!(account: acct("chris"), club: @club, role: :default)
    @other = Golfer.create!(account: acct("bobby"), club: @club, role: :default)

    @trip = @club.trips.create!(name: "Pebble 2026")
    course = @club.courses.create!(name: "Pebble Beach", region: "West", address: "1700 17 Mile Dr")
    @timed = @trip.rounds.create!(plays_on: Date.new(2026, 6, 1), tee_time: "8:30 AM", course: course)
    @allday = @trip.rounds.create!(plays_on: Date.new(2026, 6, 2))
    @unchosen = @trip.rounds.create!(plays_on: Date.new(2026, 6, 3))
    night = @trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 30)

    @me.golfer_rounds.create!(round: @timed)
    @me.golfer_rounds.create!(round: @allday)
    @me.golfer_nights.create!(night: night)
    GolferTrip.create!(golfer: @me, trip: @trip, cost: 100)

    # The other golfer chose the round @me did not, so it must never leak into @me's file.
    @other.golfer_rounds.create!(round: @unchosen)
    GolferTrip.create!(golfer: @other, trip: @trip, cost: 100)
  end

  def acct(local)
    Account.create!(first_name: local.capitalize, email: "#{local}@example.com", password: @pw)
  end

  def login(golfer)
    post login_path, params: { email: golfer.account.email, password: @pw }
  end

  test "a registered golfer downloads a valid .ics of their own itinerary" do
    login(@me)
    get club_trip_calendar_path(@club, @trip)
    assert_response :success
    assert_match "text/calendar", response.media_type
    assert_match(/attachment/, response.headers["Content-Disposition"])
    assert_match(/pebble-2026-itinerary\.ics/, response.headers["Content-Disposition"])

    body = response.body
    assert_match "BEGIN:VCALENDAR", body
    assert_match "END:VCALENDAR", body
    assert_equal 3, body.scan("BEGIN:VEVENT").size # two rounds + one night
    assert_match "Pebble Beach · Pebble 2026 (tee 8:30 AM)", body
    assert_match "LOCATION:1700 17 Mile Dr", body
  end

  test "a tee time becomes a timed event and a round without one is all-day" do
    login(@me)
    get club_trip_calendar_path(@club, @trip)
    assert_match "DTSTART:20260601T083000", response.body          # timed, from the tee time
    assert_match "DTSTART;VALUE=DATE:20260602", response.body      # all-day round
    assert_match "DTSTART;VALUE=DATE:20260601", response.body      # all-day night
  end

  test "the file contains only the golfer's own selections" do
    login(@me)
    get club_trip_calendar_path(@club, @trip)
    # @unchosen (the other golfer's pick) starts 6/3; no event may start then (6/3 appears only
    # as the exclusive all-day DTEND of @me's 6/2 round, never as a DTSTART).
    assert_no_match(/DTSTART(;VALUE=DATE)?:20260603/, response.body)
  end

  test "a golfer with no reservation is nudged to sign up" do
    login(@owner) # registered for nothing
    get club_trip_calendar_path(@club, @trip)
    assert_redirected_to club_dashboard_path(@club)
    assert_match(/Sign up for Pebble 2026/, flash[:alert])
  end

  test "another club's trip calendar is a 404" do
    other_club = Club.create!(name: "Brooklyn")
    Golfer.create!(account: acct("johnny"), club: other_club, role: :owner)
    stranger_trip = other_club.trips.create!(name: "Shinnecock")
    login(@me)
    get club_trip_calendar_path(@club, stranger_trip.id)
    assert_response :not_found
  end

  test "a logged-out visitor is sent to sign in" do
    get club_trip_calendar_path(@club, @trip)
    assert_redirected_to login_path
  end

  test "the dashboard offers an add-to-calendar link on an active reservation" do
    @trip.update!(active: true)
    login(@me)
    get club_dashboard_path(@club)
    assert_select "a[href=?]", club_trip_calendar_path(@club, @trip), text: /Add to calendar/
  end
end
