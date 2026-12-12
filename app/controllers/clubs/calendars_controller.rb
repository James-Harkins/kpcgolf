module Clubs
  # A golfer exports their own itinerary (the rounds and nights they signed up for) for a trip
  # as a downloadable .ics calendar file. Club-scoped; only ever the current golfer's own
  # reservation, so there's no cross-golfer exposure.
  class CalendarsController < BaseController
    def show
      @trip = current_club.trips.find(params[:trip_id])
      reservation = current_golfer.golfer_trips.find_by(trip_id: @trip.id)
      unless reservation
        return redirect_to club_dashboard_path(current_club),
                           alert: "Sign up for #{@trip.name} to add it to your calendar."
      end

      send_data reservation.to_ics,
                type: "text/calendar; charset=utf-8",
                disposition: "attachment",
                filename: reservation.ics_filename
    end
  end
end
