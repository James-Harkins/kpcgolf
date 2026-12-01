require "test_helper"

class TournamentMatchupResultTest < ActiveSupport::TestCase
  test "team_points scores 1 for a win and 0.5 each for a tie" do
    club = Club.create!(name: "C")
    trip = club.trips.create!(name: "T")
    r1 = trip.rounds.create!(plays_on: Date.new(2026, 6, 1), is_tournament_round: true)
    r2 = trip.rounds.create!(plays_on: Date.new(2026, 6, 2), is_tournament_round: true)

    r1.tournament_matchup_results.create!(matchup_group: 1, result: "A")
    r1.tournament_matchup_results.create!(matchup_group: 2, result: "B")
    r2.tournament_matchup_results.create!(matchup_group: 1, result: "tie")

    points = TournamentMatchupResult.team_points(trip)
    assert_in_delta 1.5, points["A"], 0.001
    assert_in_delta 1.5, points["B"], 0.001
  end

  test "team_points is scoped to the trip" do
    club = Club.create!(name: "C")
    trip = club.trips.create!(name: "T")
    other = club.trips.create!(name: "Other")
    r = trip.rounds.create!(plays_on: Date.new(2026, 6, 1), is_tournament_round: true)
    ro = other.rounds.create!(plays_on: Date.new(2026, 6, 1), is_tournament_round: true)
    r.tournament_matchup_results.create!(matchup_group: 1, result: "A")
    ro.tournament_matchup_results.create!(matchup_group: 1, result: "A")

    assert_in_delta 1.0, TournamentMatchupResult.team_points(trip)["A"], 0.001
  end
end
