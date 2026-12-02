module Clubs
  # Completed trips with their frozen financial snapshots. Admins only.
  class PreviousTripsController < BaseController
    before_action :require_admin

    def index
      @trips = current_club.trips.where(completed: true)
        .includes(:trip_financial_summary).order(created_at: :desc)
      @all_time_attendees = current_club.golfer_trips.distinct.count(:golfer_id)
    end
  end
end
