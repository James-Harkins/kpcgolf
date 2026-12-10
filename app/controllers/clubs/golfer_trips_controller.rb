module Clubs
  class GolferTripsController < BaseController
    before_action :require_admin

    # Settle the remaining balance in one click (a payment for whatever's still owed).
    def mark_paid
      golfer_trip = current_club.golfer_trips.find(params[:id])
      return redirect_to(finances_path(golfer_trip), alert: "This trip is settled. Unsettle it to record payments.") if golfer_trip.trip.settled?

      was_paid = golfer_trip.is_paid?
      golfer_trip.mark_paid!
      GolferMailer.balance_paid(golfer_trip).deliver_later unless was_paid
      redirect_to finances_path(golfer_trip), notice: "Marked #{golfer_trip.golfer.display_name} paid in full."
    end

    # Owner/admin discount (negative) or surcharge (positive) on a golfer's cost, with a reason.
    # A discount is absorbed by the committee in the settlement; a surcharge offsets their cost.
    def adjust
      golfer_trip = current_club.golfer_trips.find(params[:id])
      return redirect_to(finances_path(golfer_trip), alert: "This trip is finalized. Reopen it to adjust a cost.") unless golfer_trip.trip.editable?

      if golfer_trip.adjust_cost(adjustment: params[:cost_adjustment], note: params[:adjustment_note])
        redirect_to finances_path(golfer_trip), notice: "Updated #{golfer_trip.golfer.display_name}'s cost."
      else
        redirect_to finances_path(golfer_trip), alert: golfer_trip.errors.full_messages.to_sentence
      end
    end

    # Remove a golfer's reservation for a trip, clearing their nights and rounds too. Refused
    # if money has changed hands (return it first) or the trip is already completed, so the
    # books never lose a paid reservation.
    def destroy
      golfer_trip = current_club.golfer_trips.find(params[:id])
      trip = golfer_trip.trip
      destination = club_finances_path(current_club, trip_id: trip.id)

      if trip.completed?
        return redirect_to destination, alert: "This trip is completed; its reservations are locked."
      end
      if golfer_trip.total_paid.positive?
        return redirect_to destination, alert: "#{golfer_trip.golfer.display_name} has payments on file. Record a return to zero the balance before deleting the reservation."
      end

      name = golfer_trip.golfer.display_name
      golfer_trip.transaction do
        golfer_trip.golfer.golfer_nights.where(night_id: trip.nights.select(:id)).delete_all
        golfer_trip.golfer.golfer_rounds.where(round_id: trip.rounds.select(:id)).delete_all
        golfer_trip.destroy!
        # On an even_split trip the share depends on the headcount, so removing this golfer
        # changes everyone else's cost; reprice the remaining roster now the count is down.
        trip.reprice_all! if trip.even_split?
      end
      redirect_to destination, notice: "Deleted #{name}'s reservation for #{trip.name}."
    end

    # Owner/admin edits any golfer's night/round selections for a trip. Cost and balance
    # recompute on save, preserving payments and any manual cost adjustment.
    def edit
      @golfer_trip = current_club.golfer_trips.find(params[:id])
      @golfer = @golfer_trip.golfer
      @trip = @golfer_trip.trip
      @nights = @trip.nights.order(:stay_on)
      @rounds = @trip.rounds.order(:plays_on)
      @selected_night_ids = @golfer.golfer_nights.where(night_id: @nights.select(:id)).pluck(:night_id).to_set
      @selected_round_ids = @golfer.golfer_rounds.where(round_id: @rounds.select(:id)).pluck(:round_id).to_set
    end

    def update
      golfer_trip = current_club.golfer_trips.find(params[:id])
      trip = golfer_trip.trip
      return redirect_to(finances_path(golfer_trip), alert: "This trip is finalized. Reopen it to edit a reservation.") unless trip.editable?

      ActiveRecord::Base.transaction do
        GolferTripFacade.update_selections(golfer_trip, edit_params)
        golfer_trip.save!
        golfer_trip.reprice!
      end
      redirect_to finances_path(golfer_trip), notice: "Updated #{golfer_trip.golfer.display_name}'s reservation for #{trip.name}."
    end

    private

    def edit_params
      params.permit(:full_trip, nights: [], rounds: [])
    end

    def finances_path(golfer_trip)
      club_finances_path(current_club, trip_id: golfer_trip.trip_id, anchor: "gt-#{golfer_trip.id}")
    end
  end
end
