require "test_helper"

class TournamentTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "Club A")
    @owner_acct = Account.create!(first_name: "Owner", email: "owner@example.com", password: @pw)
    @owner = Golfer.create!(account: @owner_acct, club: @club, role: :owner)
    @member_acct = Account.create!(first_name: "Member", email: "member@example.com", password: @pw)
    @member = Golfer.create!(account: @member_acct, club: @club, role: :default)

    @trip = @club.trips.create!(name: "2026")
    @scoring_round = @trip.rounds.create!(plays_on: Date.new(2026, 6, 1), is_tournament_round: false)
    @tournament_round = @trip.rounds.create!(plays_on: Date.new(2026, 6, 2), is_tournament_round: true)

    @golfers = Array.new(4) do |i|
      acct = Account.create!(first_name: "P#{i}", email: "p#{i}@example.com", password: @pw)
      g = Golfer.create!(account: acct, club: @club, nickname: "P#{i}")
      g.golfer_rounds.create!(round: @tournament_round)        # a participant
      g.golfer_rounds.create!(round: @scoring_round, score: 80 + i * 5) # seed score
      g
    end
    @trip.activate!
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  # Teams can't be generated until both captains are chosen.
  def set_captains
    @trip.update!(captain_a_id: @golfers[0].id, captain_b_id: @golfers[1].id)
  end

  test "admin generates balanced teams for the tournament round" do
    login(@owner_acct)
    get club_trip_tournament_path(@club, @trip)
    assert_response :success

    set_captains
    assert_difference "TournamentAssignment.count", 4 do
      post club_trip_generate_tournament_path(@club, @trip)
    end
    teams = @trip.tournament_assignments.where(round: @tournament_round).group(:team).count
    assert_equal 2, teams["A"]
    assert_equal 2, teams["B"]
  end

  test "generating teams is refused until both captains are set" do
    login(@owner_acct)
    assert_no_difference "TournamentAssignment.count" do
      post club_trip_generate_tournament_path(@club, @trip)
    end
    assert_redirected_to club_trip_tournament_path(@club, @trip)
    assert_equal "Set both captains before generating teams.", flash[:alert]
  end

  test "admin records a matchup result and it feeds standings" do
    login(@owner_acct)
    set_captains
    post club_trip_generate_tournament_path(@club, @trip)

    patch club_trip_tournament_matchup_result_path(@club, @trip, round_id: @tournament_round.id),
          params: { results: { "1" => "A" } }
    assert_redirected_to club_trip_tournament_path(@club, @trip)
    assert_equal 1.0, TournamentMatchupResult.team_points(@trip)["A"]
  end

  test "auto-pick captains sets the two best scorers when within two strokes" do
    login(@owner_acct)
    @golfers[0].golfer_rounds.find_by(round: @scoring_round).update!(score: 80)
    @golfers[1].golfer_rounds.find_by(round: @scoring_round).update!(score: 81)
    post club_trip_auto_captains_tournament_path(@club, @trip)
    @trip.reload
    assert_equal @golfers[0].id, @trip.captain_a_id
    assert_equal @golfers[1].id, @trip.captain_b_id
  end

  test "auto-pick captains refuses when the top two are more than two strokes apart" do
    login(@owner_acct)
    # setup scores are 80, 85, 90, 95: the top two differ by 5
    post club_trip_auto_captains_tournament_path(@club, @trip)
    assert_nil @trip.reload.captain_a_id
  end

  test "admin overrides a single assignment" do
    login(@owner_acct)
    set_captains
    post club_trip_generate_tournament_path(@club, @trip)
    a = @trip.tournament_assignments.find_by(team: "A")

    patch club_trip_tournament_assignment_path(@club, @trip, a), params: { team: "B" }
    assert_equal "B", a.reload.team
  end

  test "admin enters and saves stroke scores" do
    login(@owner_acct)
    get edit_club_trip_round_scores_path(@club, @trip, @scoring_round)
    assert_response :success

    gr = @golfers.first.golfer_rounds.find_by(round: @scoring_round)
    patch club_trip_round_scores_path(@club, @trip, @scoring_round), params: { scores: { gr.id.to_s => "72" } }
    assert_equal 72, gr.reload.score
  end

  test "scores are refused on a tournament round" do
    login(@owner_acct)
    get edit_club_trip_round_scores_path(@club, @trip, @tournament_round)
    assert_redirected_to club_trip_tournament_path(@club, @trip)
  end

  test "scoreboard renders" do
    login(@owner_acct)
    get club_trip_scoreboard_path(@club, @trip)
    assert_response :success
  end

  test "a default golfer cannot reach the tournament or generate teams" do
    login(@member_acct)
    get club_trip_tournament_path(@club, @trip)
    assert_redirected_to club_dashboard_path(@club)
    assert_no_difference "TournamentAssignment.count" do
      post club_trip_generate_tournament_path(@club, @trip)
    end
  end

  test "another club's admin gets 404 on every tournament surface" do
    login(@owner_acct)
    set_captains
    post club_trip_generate_tournament_path(@club, @trip)
    a = @trip.tournament_assignments.first

    other_club = Club.create!(name: "Club B")
    other_acct = Account.create!(first_name: "Other", email: "other@example.com", password: @pw)
    Golfer.create!(account: other_acct, club: other_club, role: :owner)
    login(other_acct)

    get "/c/#{@club.slug}/trips/#{@trip.id}/tournament"
    assert_response :not_found
    get "/c/#{@club.slug}/trips/#{@trip.id}/scoreboard"
    assert_response :not_found
    get "/c/#{@club.slug}/trips/#{@trip.id}/rounds/#{@scoring_round.id}/scores/edit"
    assert_response :not_found
    patch "/c/#{@club.slug}/trips/#{@trip.id}/tournament/assignments/#{a.id}", params: { team: "B" }
    assert_response :not_found
    assert_equal "A", a.reload.team if a.team == "A"
  end
end
