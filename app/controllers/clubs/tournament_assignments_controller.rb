module Clubs
  # Manual override of a single player's team or matchup group. Admin-only, premium-gated,
  # scoped through the trip so a forged cross-trip assignment id 404s.
  class TournamentAssignmentsController < BaseController
    before_action :require_admin
    before_action :set_trip
    before_action :require_tournament_unlock

    def update
      assignment = @trip.tournament_assignments.find(params[:id])
      assignment.update!(params.permit(:team, :matchup_group))
      redirect_to club_trip_tournament_path(current_club, @trip), notice: "Assignment updated."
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
