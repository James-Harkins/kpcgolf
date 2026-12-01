module Clubs
  # Enter the winner (A, B, or tie) for each matchup group in a tournament round.
  # Admin-only, premium-gated, scoped through the trip's own rounds.
  class TournamentMatchupResultsController < BaseController
    before_action :require_admin
    before_action :set_trip
    before_action :require_tournament_unlock

    def update
      round = @trip.rounds.find(params[:round_id])
      params.fetch(:results, {}).each do |matchup_group, result|
        next if result.blank?

        record = round.tournament_matchup_results.find_or_initialize_by(matchup_group: matchup_group.to_i)
        record.update!(result: result)
      end
      redirect_to club_trip_tournament_path(current_club, @trip), notice: "Results saved."
    end

    private

    def set_trip
      @trip = current_club.trips.find(params[:trip_id])
    end

    def require_tournament_unlock
      require_unlock(:tournament, club_trip_path(current_club, @trip))
    end
  end
end
