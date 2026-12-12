require "test_helper"

# Read-only career-history query methods on Golfer and GolferTrip (the career page's data layer).
class CareerTest < ActiveSupport::TestCase
  setup do
    @club = Club.create!(name: "Career Club")
    @owner = Golfer.create!(account: account("owner"), club: @club, role: :owner)
    @golfer = Golfer.create!(account: account("tony"), club: @club, role: :default, nickname: "T")

    build_prior_trip
    build_current_trip
  end

  # --- Golfer career aggregates ---

  test "career totals count trips, rounds played, and nights across all trips" do
    assert_equal 2, @golfer.career_trip_count
    assert_equal 7, @golfer.career_rounds_played   # prior: 5 played rounds, current: 2
    assert_equal 3, @golfer.career_nights          # prior: 2 nights, current: 1
  end

  test "career low round and scoring average ignore unscored rounds" do
    assert_equal 70, @golfer.career_low_round
    # scored rounds: 85, 95, 80, 82 (prior) + 70, 88 (current) = 500 / 6
    assert_in_delta 83.3, @golfer.career_scoring_average, 0.01
  end

  test "career scoring stats are nil when nothing is scored" do
    blank = Golfer.create!(account: account("blank"), club: @club, role: :default)
    assert_nil blank.career_low_round
    assert_nil blank.career_scoring_average
  end

  test "career tournament record sums wins, losses, and ties across trips" do
    rec = @golfer.career_tournament_record
    assert_equal({ wins: 1, losses: 1, ties: 1 }, rec)
  end

  test "career tournament win rate counts a tie as half a win" do
    # (1 win + 0.5 * 1 tie) / 3 decided = 0.5
    assert_in_delta 0.5, @golfer.career_tournament_win_rate, 0.001
  end

  test "career tournament win rate is nil with no tournament history" do
    blank = Golfer.create!(account: account("blank"), club: @club, role: :default)
    assert_nil blank.career_tournament_win_rate
  end

  test "attendance streak counts consecutive most-recent trips attended" do
    assert_equal 2, @golfer.attendance_streak
  end

  test "attendance streak breaks when the most recent trip was missed" do
    skipper = Golfer.create!(account: account("skip"), club: @club, role: :default)
    # attended the prior trip only, not the current one
    GolferTrip.create!(golfer: skipper, trip: @prior, cost: 0)
    assert_equal 0, skipper.attendance_streak
  end

  test "career_golfer_trips returns the golfer's trips newest first" do
    assert_equal [ @current.id, @prior.id ], @golfer.career_golfer_trips.map(&:trip_id)
  end

  # --- GolferTrip per-trip pieces ---

  test "round_results returns every played round in date order, including unscored ones" do
    results = @prior_gt.round_results
    assert_equal [ @ra.id, @rb.id, @t1.id, @t2.id, @rd.id ], results.map(&:round_id)
    assert_equal [ 85, 95, 80, 82, nil ], results.map(&:score)
  end

  test "tournament_teams lists the golfer's drawn team(s) for the trip" do
    assert_equal [ "A" ], @prior_gt.tournament_teams
    assert_equal [ "B" ], @current_gt.tournament_teams
  end

  test "tournament_outcomes classify win, loss, and tie from the golfer's team" do
    outcomes = @prior_gt.tournament_outcomes
    assert_equal [ :win, :tie ], outcomes.map { |o| o[:outcome] }
    assert_equal [ :loss ], @current_gt.tournament_outcomes.map { |o| o[:outcome] }
  end

  test "tournament_outcome is nil for a round with no result entered" do
    # add a tournament round with an assignment but no matchup result
    pending = @current.rounds.create!(plays_on: Date.new(2026, 6, 3), is_tournament_round: true)
    TournamentAssignment.create!(trip: @current, golfer: @golfer, round: pending,
                                 team: "A", matchup_group: 1, match_type: "2v2")
    outcome = @current_gt.tournament_outcomes.find { |o| o[:round].id == pending.id }
    assert_nil outcome[:outcome]
  end

  test "tournament_points award 1 for a win and 0.5 for a tie" do
    assert_in_delta 1.5, @prior_gt.tournament_points, 0.001
    assert_in_delta 0.0, @current_gt.tournament_points, 0.001
  end

  test "tournament_record and participant flag reflect per-trip play" do
    assert @prior_gt.tournament_participant?
    assert_equal({ wins: 1, losses: 0, ties: 1 }, @prior_gt.tournament_record)
    assert_not GolferTrip.create!(golfer: @owner, trip: @prior, cost: 0).tournament_participant?
  end

  test "bed_label joins house, bedroom, and description, and is nil when unassigned" do
    assert_equal "Lake House · Master Suite · King by the window", @prior_gt.bed_label
    assert_nil @current_gt.bed_label
  end

  private

  def account(local)
    Account.create!(first_name: local.capitalize, email: "#{local}@example.com", password: "longenoughpass1")
  end

  def build_prior_trip
    @prior = @club.trips.create!(name: "Prior", completed: true)
    @ra = @prior.rounds.create!(plays_on: Date.new(2025, 6, 1), cost: 50)
    @rb = @prior.rounds.create!(plays_on: Date.new(2025, 6, 2), cost: 50)
    @rd = @prior.rounds.create!(plays_on: Date.new(2025, 6, 5), cost: 50)
    @t1 = @prior.rounds.create!(plays_on: Date.new(2025, 6, 3), is_tournament_round: true)
    @t2 = @prior.rounds.create!(plays_on: Date.new(2025, 6, 4), is_tournament_round: true)

    @golfer.golfer_rounds.create!(round: @ra, score: 85)
    @golfer.golfer_rounds.create!(round: @rb, score: 95)
    @golfer.golfer_rounds.create!(round: @rd, score: nil) # played, not yet scored
    @golfer.golfer_rounds.create!(round: @t1, score: 80)
    @golfer.golfer_rounds.create!(round: @t2, score: 82)

    n1 = @prior.nights.create!(stay_on: Date.new(2025, 6, 1), cost: 30)
    n2 = @prior.nights.create!(stay_on: Date.new(2025, 6, 2), cost: 30)
    @golfer.golfer_nights.create!(night: n1)
    @golfer.golfer_nights.create!(night: n2)

    TournamentAssignment.create!(trip: @prior, golfer: @golfer, round: @t1,
                                 team: "A", matchup_group: 1, match_type: "2v2")
    TournamentAssignment.create!(trip: @prior, golfer: @golfer, round: @t2,
                                 team: "A", matchup_group: 1, match_type: "2v2")
    TournamentMatchupResult.create!(round: @t1, matchup_group: 1, result: "A")   # win
    TournamentMatchupResult.create!(round: @t2, matchup_group: 1, result: "tie") # tie

    @prior_gt = GolferTrip.create!(golfer: @golfer, trip: @prior, cost: 100)
    @prior_gt.payments.create!(amount: 60)

    house = @prior.houses.create!(name: "Lake House")
    bedroom = house.bedrooms.create!(name: "Master Suite")
    bed = bedroom.beds.create!(description: "King by the window", capacity: 1, rank: 1)
    @prior_gt.update!(bed: bed)
  end

  def build_current_trip
    @current = @club.trips.create!(name: "Current")
    @rc = @current.rounds.create!(plays_on: Date.new(2026, 6, 1), cost: 50)
    @t3 = @current.rounds.create!(plays_on: Date.new(2026, 6, 2), is_tournament_round: true)

    @golfer.golfer_rounds.create!(round: @rc, score: 70) # career low
    @golfer.golfer_rounds.create!(round: @t3, score: 88)

    nc = @current.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 30)
    @golfer.golfer_nights.create!(night: nc)

    TournamentAssignment.create!(trip: @current, golfer: @golfer, round: @t3,
                                 team: "B", matchup_group: 1, match_type: "2v2")
    TournamentMatchupResult.create!(round: @t3, matchup_group: 1, result: "A") # loss for B

    @current_gt = GolferTrip.create!(golfer: @golfer, trip: @current, cost: 100)
  end
end
