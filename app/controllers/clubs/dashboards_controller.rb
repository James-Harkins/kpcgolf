module Clubs
  class DashboardsController < BaseController
    def show
      @active_trip = current_club.active_trip
    end
  end
end
