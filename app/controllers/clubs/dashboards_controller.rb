module Clubs
  class DashboardsController < BaseController
    def show
      @active_trips = current_club.active_trips.to_a
      @my_golfer_trips = current_golfer.golfer_trips
        .where(trip_id: @active_trips.map(&:id)).index_by(&:trip_id)
    end
  end
end
