module Clubs
  class RoundsController < BaseController
    before_action :require_owner # trip setup is owner-only
    before_action :set_trip
    before_action :set_round, only: [ :edit, :update, :destroy ]

    def new
      @round = @trip.rounds.new
    end

    def create
      @round = @trip.rounds.new(round_params)
      if @round.save
        redirect_to edit_club_trip_path(current_club, @trip), notice: "Round added."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      if @round.update(round_params)
        redirect_to edit_club_trip_path(current_club, @trip), notice: "Round updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      @round.destroy
      redirect_to edit_club_trip_path(current_club, @trip), notice: "Round removed."
    end

    private

    def set_trip
      @trip = current_club.trips.find(params[:trip_id])
    end

    def set_round
      @round = @trip.rounds.find(params[:id])
    end

    def round_params
      params.require(:round).permit(:plays_on, :cost, :tee_time, :is_tournament_round, :a_la_carte, :course_id)
    end
  end
end
