module Clubs
  # Read-only leaderboard of non-tournament round scores for a trip. Admin-only,
  # premium-gated, scoped through current_club.trips.
  class ScoreboardsController < BaseController
    before_action :require_admin
    before_action :set_trip
    before_action :require_tournament_unlock

    def index
      @rounds = @trip.rounds.non_tournament.order(:plays_on).includes(:course).to_a
      golfer_rounds = GolferRound.where(round_id: @rounds.map(&:id)).to_a

      @scores = golfer_rounds.each_with_object({}) { |gr, h| (h[gr.golfer_id] ||= {})[gr.round_id] = gr.score }
      @golfers = @trip.club.golfers.where(id: golfer_rounds.map(&:golfer_id).uniq).includes(:account).to_a
        .sort_by { |g| [ average_for(g.id) || Float::INFINITY, g.display_name.to_s.downcase ] }
    end

    private

    def set_trip
      @trip = current_club.trips.find(params[:trip_id])
    end

    def require_tournament_unlock
      require_unlock(:tournament, club_trip_path(current_club, @trip))
    end

    def average_for(golfer_id)
      scores = @scores[golfer_id]&.values&.compact
      scores&.any? ? scores.sum.to_f / scores.size : nil
    end
  end
end
