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

    private

    def finances_path(golfer_trip)
      club_finances_path(current_club, trip_id: golfer_trip.trip_id, anchor: "gt-#{golfer_trip.id}")
    end
  end
end
