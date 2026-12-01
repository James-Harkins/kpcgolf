class TournamentMatchupResult < ApplicationRecord
  belongs_to :round

  validates :matchup_group, presence: true
  validates :result, inclusion: { in: %w[A B tie] }
  validates :matchup_group, uniqueness: { scope: :round_id }

  # Team standings across all of a trip's tournament rounds: 1 point per win, 0.5 per tie.
  def self.team_points(trip)
    results = joins(:round).where(rounds: { trip_id: trip.id })
    {
      "A" => results.sum { |r| r.result == "A" ? 1 : (r.result == "tie" ? 0.5 : 0) },
      "B" => results.sum { |r| r.result == "B" ? 1 : (r.result == "tie" ? 0.5 : 0) }
    }
  end
end
