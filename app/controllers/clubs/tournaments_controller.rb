module Clubs
  # The tournament hub for a trip: ranked players, per-round team pairings, captain
  # selection, and standings. Admin-only and gated behind the premium :tournament unlock.
  # Everything is scoped through current_club.trips so no club sees another's bracket.
  class TournamentsController < BaseController
    before_action :require_admin
    before_action :set_trip
    before_action :require_tournament_unlock

    def index
      @tournament_rounds = @trip.rounds.tournament.order(:plays_on).includes(:course)
      assignments = @trip.tournament_assignments.includes(:golfer, :round).to_a
      @assignments_by_round = @tournament_rounds.index_with do |round|
        assignments.select { |a| a.round_id == round.id }.group_by(&:matchup_group)
      end

      results = TournamentMatchupResult.joins(:round).where(rounds: { trip_id: @trip.id }).to_a
      @results_by_round = results.each_with_object({}) { |r, h| (h[r.round_id] ||= {})[r.matchup_group] = r }
      @team_points = TournamentMatchupResult.team_points(@trip) if results.any?

      participant_ids = assignments.map(&:golfer_id).uniq
      golfers = @trip.club.golfers.where(id: participant_ids).index_by(&:id)
      @ranked_players = participant_ids.map do |id|
        { golfer: golfers[id], avg_score: TournamentAssignment.average_ranking_score(id, @trip), source: score_source_label(id) }
      end.sort_by { |p| p[:avg_score] || Float::INFINITY }

      @has_assignments = assignments.any?
      @both_captains_set = @trip.captain_a_id.present? && @trip.captain_b_id.present?
      @team_a_name = @trip.team_a_name.presence || "Team A"
      @team_b_name = @trip.team_b_name.presence || "Team B"
      @trip_golfers = @trip.golfers.includes(:account).to_a.sort_by { |g| g.display_name.to_s.downcase }
    end

    def generate
      return redirect_to tournament_path, alert: "Set both captains before generating teams." unless both_captains_set?

      TournamentAssignment.generate_for_trip(@trip)
      redirect_to tournament_path, notice: "Teams generated."
    end

    def redraw
      return redirect_to tournament_path, alert: "Set both captains before redrawing pairings." unless both_captains_set?

      round = @trip.rounds.find(params[:round_id])
      TournamentAssignment.generate_for_round(round, @trip)
      redirect_to tournament_path, notice: "Pairings redrawn for #{round.plays_on.strftime('%B %-d')}."
    end

    def update_captains
      captain_a = @trip.golfers.find_by(id: params[:captain_a_id])
      captain_b = @trip.golfers.find_by(id: params[:captain_b_id])
      if captain_a && captain_b && captain_a == captain_b
        return redirect_to tournament_path, alert: "Captains must be different golfers."
      end

      @trip.update!(
        captain_a_id: captain_a&.id,
        captain_b_id: captain_b&.id,
        team_a_name: captain_a ? "Team #{captain_a.display_name}" : @trip.team_a_name,
        team_b_name: captain_b ? "Team #{captain_b.display_name}" : @trip.team_b_name
      )
      redirect_to tournament_path, notice: "Captains updated."
    end

    # Put the two best scorers against each other, as long as their averages are close.
    def auto_captains
      ranked = ranked_participants
      top = ranked.first(2)
      if top.size < 2 || top.any? { |r| r[:avg].nil? }
        return redirect_to tournament_path, alert: "Not enough scored players to auto-pick captains yet."
      end
      if (top[0][:avg] - top[1][:avg]).abs > 2
        return redirect_to tournament_path, alert: "The top two scorers are more than two strokes apart. Set captains manually."
      end

      a = current_club.golfers.find(top[0][:golfer_id])
      b = current_club.golfers.find(top[1][:golfer_id])
      @trip.update!(captain_a_id: a.id, captain_b_id: b.id,
                    team_a_name: "Team #{a.display_name}", team_b_name: "Team #{b.display_name}")
      redirect_to tournament_path, notice: "Captains set: #{a.display_name} vs #{b.display_name}."
    end

    private

    def set_trip
      @trip = current_club.trips.find(params[:trip_id])
    end

    def both_captains_set?
      @trip.captain_a_id.present? && @trip.captain_b_id.present?
    end

    # Participants (signed up for a tournament round) ranked by average score, best first.
    def ranked_participants
      TournamentAssignment.participant_golfer_ids(@trip)
        .map { |id| { golfer_id: id, avg: TournamentAssignment.average_ranking_score(id, @trip) } }
        .sort_by { |r| r[:avg] || Float::INFINITY }
    end

    def require_tournament_unlock
      require_unlock(:tournament, club_trip_path(current_club, @trip))
    end

    def tournament_path
      club_trip_tournament_path(current_club, @trip)
    end

    # Where a golfer's ranking score came from, for the ranked-players table.
    def score_source_label(golfer_id)
      return "this trip" if scored_on?(golfer_id, @trip.rounds.non_tournament)

      prev = TournamentAssignment.most_recent_prior_trip(@trip)
      return "#{prev.name} (fallback)" if prev && scored_on?(golfer_id, prev.rounds)

      "no history"
    end

    def scored_on?(golfer_id, rounds)
      GolferRound.where(golfer_id: golfer_id, round_id: rounds.select(:id)).where.not(score: nil).exists?
    end
  end
end
