module Clubs
  # Who's attending each night and round of a trip, plus a live open-bed count for the
  # active trip. Admins only; trip-scoped through current_club.trips like finances.
  class AttendanceController < BaseController
    before_action :require_admin

    def index
      @trip = current_club.trips.find(params[:trip_id]) if params[:trip_id].present?
      return unless @trip

      @golfers = @trip.golfers.includes(:account).to_a.sort_by { |g| g.display_name.downcase }
      @calendar = @trip.attendance_calendar

      @show_open_beds = !@trip.completed? && @trip.total_bed_spots.positive?
      @open_beds_by_night = @trip.open_bed_spots_by_night if @show_open_beds

      # Golfers playing a round on a full night with no bed; they arrange their own lodging.
      @self_lodging = @trip.self_lodging_golfer_trips
    end
  end
end
