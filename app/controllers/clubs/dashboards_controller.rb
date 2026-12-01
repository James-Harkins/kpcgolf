module Clubs
  class DashboardsController < BaseController
    def show
      @active_trip = current_club.active_trip
      @my_golfer_trip = @active_trip && current_golfer.golfer_trips.find_by(trip: @active_trip)
    end
  end
end
