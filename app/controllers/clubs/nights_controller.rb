module Clubs
  class NightsController < BaseController
    before_action :require_owner # trip setup is owner-only
    before_action :set_trip
    before_action :set_night, only: [ :edit, :update, :destroy ]

    def new
      @night = @trip.nights.new
    end

    def create
      @night = @trip.nights.new(night_params)
      if @night.save
        redirect_to edit_club_trip_path(current_club, @trip), notice: "Night added."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      if @night.update(night_params)
        redirect_to edit_club_trip_path(current_club, @trip), notice: "Night updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      @night.destroy
      redirect_to edit_club_trip_path(current_club, @trip), notice: "Night removed."
    end

    private

    def set_trip
      @trip = current_club.trips.find(params[:trip_id])
    end

    def set_night
      @night = @trip.nights.find(params[:id])
    end

    def night_params
      params.require(:night).permit(:stay_on, :cost)
    end
  end
end
