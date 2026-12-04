module Clubs
  class TripsController < BaseController
    before_action :require_admin, except: [ :show ]
    before_action :require_owner, only: [ :complete, :settle, :unsettle ]
    before_action :set_trip, only: [ :show, :edit, :update, :destroy, :activate, :complete, :settle, :unsettle ]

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
        redirect_to edit_club_trip_path(current_club, @trip), notice: "Trip created. Add its rounds and nights below."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      if @trip.update(trip_params)
        redirect_to edit_club_trip_path(current_club, @trip), notice: "Trip updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      if params[:confirm].to_s.strip == current_club.name
        @trip.destroy
        redirect_to club_dashboard_path(current_club), notice: "#{@trip.name} was cancelled."
      else
        redirect_to edit_club_trip_path(current_club, @trip), alert: "Type the club name exactly to cancel the trip. Nothing was deleted."
      end
    end

    def activate
      @trip.activate!
      redirect_to club_dashboard_path(current_club), notice: "#{@trip.name} is now the active trip."
    end

    def complete
      return redirect_to club_dashboard_path(current_club), alert: "Finalize #{@trip.name}'s expenses before marking it complete." unless @trip.completable?

      @trip.complete!
      redirect_to club_dashboard_path(current_club), notice: "#{@trip.name} is marked complete."
    end

    def settle
      return redirect_to club_finances_path(current_club, trip_id: @trip.id), alert: "#{@trip.name} can't be finalized until its last round or night has passed." unless @trip.finalizable?

      @trip.settle!
      redirect_to club_finances_path(current_club, trip_id: @trip.id), notice: "#{@trip.name}'s expenses are finalized; the committee settlement is ready."
    end

    def unsettle
      return redirect_to club_finances_path(current_club, trip_id: @trip.id), alert: "#{@trip.name} is complete; its books can't be reopened." if @trip.completed?

      @trip.unsettle!
      redirect_to club_finances_path(current_club, trip_id: @trip.id), notice: "#{@trip.name}'s expenses are reopened for editing."
    end

    private

    def set_trip
      @trip = current_club.trips.find(params[:id])
    end

    def trip_params
      params.require(:trip).permit(:name, :starts_on, :deposit_due_date, :first_night_free, :treasurer_id)
    end
  end
end
