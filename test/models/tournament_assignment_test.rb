require "test_helper"

class TournamentAssignmentTest < ActiveSupport::TestCase
  # --- build_groups: tail handling for every N mod 4 ---

  test "build_groups splits into fours with the right tails" do
    r = (1..12).to_a
    assert_equal [ 4, 4 ], TournamentAssignment.build_groups(r.first(8)).map(&:size)      # 0
    assert_equal [ 4, 3 ], TournamentAssignment.build_groups(r.first(7)).map(&:size)      # 3
    assert_equal [ 4, 2 ], TournamentAssignment.build_groups(r.first(6)).map(&:size)      # 2
    assert_equal [ 4, 3, 2 ], TournamentAssignment.build_groups(r.first(9)).map(&:size)   # 1
    assert_equal [ 3, 2 ], TournamentAssignment.build_groups(r.first(5)).map(&:size)      # 1 (small)
    assert_equal [ 3 ], TournamentAssignment.build_groups(r.first(3)).map(&:size)
    assert_equal [ 2 ], TournamentAssignment.build_groups(r.first(2)).map(&:size)
  end

  test "build_groups preserves rank order across the split" do
    assert_equal [ [ 1, 2, 3, 4 ], [ 5, 6, 7 ] ], TournamentAssignment.build_groups((1..7).to_a)
  end

  # --- apply_groups: positional A/B and equal rank sums ---

  test "a foursome puts positions 0 and 3 on A, 1 and 2 on B" do
    club = Club.create!(name: "C")
    trip = club.trips.create!(name: "T")
    round = trip.rounds.create!(plays_on: Date.new(2026, 6, 1), is_tournament_round: true)
    golfers = Array.new(4) { |i| make_golfer(club, i) }

    TournamentAssignment.apply_groups([ golfers.map(&:id) ], trip, round)

    a = TournamentAssignment.where(trip: trip, round: round, team: "A").pluck(:golfer_id)
    b = TournamentAssignment.where(trip: trip, round: round, team: "B").pluck(:golfer_id)
    assert_equal [ golfers[0].id, golfers[3].id ].sort, a.sort
    assert_equal [ golfers[1].id, golfers[2].id ].sort, b.sort
  end

  # --- average_ranking_score: this trip, club-scoped fallback, no history ---

  test "average_ranking_score averages this trip's non-tournament scores" do
    club = Club.create!(name: "C")
    trip = club.trips.create!(name: "T")
    g = make_golfer(club, 0)
    r1 = trip.rounds.create!(plays_on: Date.new(2026, 6, 1), is_tournament_round: false)
    r2 = trip.rounds.create!(plays_on: Date.new(2026, 6, 2), is_tournament_round: false)
    g.golfer_rounds.create!(round: r1, score: 80)
    g.golfer_rounds.create!(round: r2, score: 90)

    assert_in_delta 85.0, TournamentAssignment.average_ranking_score(g.id, trip), 0.001
  end

  test "average_ranking_score falls back to the most recent prior completed trip in the club" do
    club = Club.create!(name: "C")
    g = make_golfer(club, 0)

    prior = club.trips.create!(name: "Prior", completed: true)
    pr = prior.rounds.create!(plays_on: Date.new(2025, 6, 1), is_tournament_round: false)
    g.golfer_rounds.create!(round: pr, score: 100)

    current = club.trips.create!(name: "Current")
    current.rounds.create!(plays_on: Date.new(2026, 6, 1), is_tournament_round: false)

    assert_in_delta 100.0, TournamentAssignment.average_ranking_score(g.id, current), 0.001
  end

  test "the prior-trip fallback never reaches across clubs" do
    club_a = Club.create!(name: "A")
    club_b = Club.create!(name: "B")
    acct = Account.create!(first_name: "Shared", email: "shared@example.com", password: "longenoughpass1")
    ga = Golfer.create!(account: acct, club: club_a)
    gb = Golfer.create!(account: Account.create!(first_name: "X", email: "x@example.com", password: "longenoughpass1"), club: club_b)

    # club B has a completed trip with a score for its golfer; club A must not see it.
    prior_b = club_b.trips.create!(name: "B Prior", completed: true)
    rb = prior_b.rounds.create!(plays_on: Date.new(2025, 6, 1), is_tournament_round: false)
    gb.golfer_rounds.create!(round: rb, score: 70)

    current_a = club_a.trips.create!(name: "A Current")
    current_a.rounds.create!(plays_on: Date.new(2026, 6, 1), is_tournament_round: false)

    assert_nil TournamentAssignment.average_ranking_score(ga.id, current_a)
  end

  private

  def make_golfer(club, i)
    acct = Account.create!(first_name: "G#{i}", email: "g#{i}-#{club.id}@example.com", password: "longenoughpass1")
    Golfer.create!(account: acct, club: club, nickname: "G#{i}")
  end
end
