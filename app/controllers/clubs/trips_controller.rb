module Clubs
  class TripsController < BaseController
    # The owner owns the trip structure: only they create, edit, set up, open, delete, or
    # finalize a trip. Admins operate a trip (finances, beds, tournament, expenses) but don't
    # shape it. `show` stays open to any club member.
    before_action :require_owner, except: [ :show ]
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
      if @trip.planning_format.blank?
        @trip.errors.add(:planning_format, "is required: choose how this trip's costs are figured")
        render :new, status: :unprocessable_entity
      elsif @trip.save
        redirect_to edit_club_trip_path(current_club, @trip), notice: "Trip created. Add its rounds and nights below."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      if registrations_lock_format?
        return redirect_to edit_club_trip_path(current_club, @trip),
          alert: "You can't change the cost format once golfers have registered. Delete their reservations first."
      end

      if @trip.update(trip_params)
        # A cost-model change rewrites everyone's cost, so reprice the whole roster.
        if @trip.saved_change_to_planning_format? || @trip.saved_change_to_even_split_basis? || @trip.saved_change_to_budget?
          @trip.reprice_all!
        end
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
      unless @trip.openable?
        return redirect_to club_dashboard_path(current_club),
          alert: "Add at least one round and one night before opening #{@trip.name} for registration."
      end

      @trip.activate!
      redirect_to club_dashboard_path(current_club), notice: "#{@trip.name} is now open for registration."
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
      permitted = params.require(:trip).permit(:name, :starts_on, :deposit_due_date, :balance_due_date,
                                               :first_night_free, :treasurer_id, :planning_format,
                                               :even_split_basis, :budget)
      # Blank enum values would raise on assignment; normalize the "pick one" placeholders to nil.
      permitted[:planning_format] = permitted[:planning_format].presence
      permitted[:even_split_basis] = permitted[:even_split_basis].presence
      permitted
    end

    # The cost format can't change once golfers are on the books, since it would silently
    # rewrite everyone's cost (and in even_split flip the committee from free to owing).
    def registrations_lock_format?
      new_format = trip_params[:planning_format]
      new_format.present? && new_format != @trip.planning_format && @trip.golfer_trips.exists?
    end
  end
end
