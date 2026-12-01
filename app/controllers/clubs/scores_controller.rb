module Clubs
  # Stroke-score entry for a non-tournament round; these scores feed the tournament
  # ranking. Admin-only, premium-gated, scoped through the trip's own rounds.
  class ScoresController < BaseController
    before_action :require_admin
    before_action :set_round
    before_action :require_tournament_unlock

    def edit
      return redirect_tournament_only if @round.is_tournament_round?

      @golfer_rounds = @round.golfer_rounds.includes(golfer: :account).to_a
        .sort_by { |gr| gr.golfer.display_name.to_s.downcase }
    end

    def update
      return redirect_tournament_only if @round.is_tournament_round?

      params.fetch(:scores, {}).each do |golfer_round_id, score|
        golfer_round = @round.golfer_rounds.find_by(id: golfer_round_id)
        golfer_round&.update!(score: score.presence && score.to_i)
      end
      redirect_to edit_club_trip_round_scores_path(current_club, @trip, @round), notice: "Scores saved."
    end

    private

    def set_round
      @trip = current_club.trips.find(params[:trip_id])
      @round = @trip.rounds.find(params[:round_id])
    end

    def require_tournament_unlock
      require_unlock(:tournament, club_trip_path(current_club, @trip))
    end

    def redirect_tournament_only
      redirect_to club_trip_tournament_path(current_club, @trip), alert: "Scores aren't tracked for tournament rounds."
    end
  end
end
