module Clubs
  # A golfer's multi-year career page. A golfer may always view their own; viewing anyone
  # else's is admin/owner-only, matching the roster (members#index is admin-only). The lookup
  # is scoped through current_club.golfers so no club can reach another's careers.
  class CareersController < BaseController
    def show
      @golfer = current_club.golfers.includes(:account).find(params[:id])
      unless @golfer == current_golfer || current_golfer.admin_or_owner?
        return redirect_to club_dashboard_path(current_club), alert: "You can only view your own career."
      end

      @career_trips = @golfer.career_golfer_trips
      # Trips the viewer signed up for: photos only surface to golfers who were on the trip.
      @viewer_trip_ids = current_golfer.golfer_trips.pluck(:trip_id).to_set
    end
  end
end
