module Clubs
  class DashboardsController < BaseController
    def show
      @active_trips = current_club.active_trips.to_a
      @my_golfer_trips = current_golfer.golfer_trips
        .where(trip_id: @active_trips.map(&:id)).index_by(&:trip_id)
      # Draft trips (not active, not completed) are only reachable from here, and only
      # the committee sets them up, so surface them for admins/owners alone.
      @draft_trips = if current_golfer.admin_or_owner?
        current_club.trips.where(active: false, completed: false).order(:starts_on, :id).to_a
      else
        []
      end
    end
  end
end
