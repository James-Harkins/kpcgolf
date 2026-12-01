module Clubs
  # Who's in for the active trip, visible to every club member. Admins also see money.
  class RostersController < BaseController
    def index
      @trip = current_club.active_trip
      @golfer_trips = @trip ? @trip.golfer_trips.includes(:golfer).to_a : []
      @golfer_trips.sort_by! do |gt|
        [ gt.golfer.admin_or_owner? ? 0 : 1, gt.golfer.display_name.downcase ]
      end
    end
  end
end
