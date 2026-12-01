module Clubs
  class TripsController < BaseController
    before_action :require_admin, except: [ :index, :show ]
    before_action :set_trip, only: [ :show, :edit, :update, :destroy, :activate, :complete ]

    def index
      @trips = current_club.trips.order(active: :desc, created_at: :desc)
    end

    def show
      @rounds = @trip.rounds.order(:plays_on)
      @nights = @trip.nights.order(:stay_on)
    end

    def new
      @trip = current_club.trips.new
    end

    def create
      @trip = current_club.trips.new(trip_params)
      if @trip.save
        redirect_to club_trip_path(current_club, @trip), notice: "Trip created."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      if @trip.update(trip_params)
        redirect_to club_trip_path(current_club, @trip), notice: "Trip updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      @trip.destroy
      redirect_to club_trips_path(current_club), notice: "Trip deleted."
    end

    def activate
      @trip.activate!
      redirect_to club_trip_path(current_club, @trip), notice: "#{@trip.name} is now the active trip."
    end

    def complete
      @trip.update!(completed: true)
      redirect_to club_trip_path(current_club, @trip), notice: "#{@trip.name} is marked complete."
    end

    private

    def set_trip
      @trip = current_club.trips.find(params[:id])
    end

    def trip_params
      params.require(:trip).permit(:name, :starts_on, :deposit_due_date)
    end
  end
end
