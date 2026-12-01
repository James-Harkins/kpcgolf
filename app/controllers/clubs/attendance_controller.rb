module Clubs
  # Who's attending each night and round of a trip, plus a live open-bed count for the
  # active trip. Admins only; trip-scoped through current_club.trips like finances.
  class AttendanceController < BaseController
    before_action :require_admin

    def index
      @trip = params[:trip_id].present? ? current_club.trips.find(params[:trip_id]) : current_club.active_trip
      @trips = current_club.trips.order(active: :desc, created_at: :desc)
      return unless @trip

      @nights = @trip.nights.order(:stay_on).to_a
      @rounds_by_date = @trip.rounds.index_by(&:plays_on)
      @golfers = @trip.golfers.includes(:account).to_a.sort_by { |g| g.display_name.downcase }
      @calendar = @trip.attendance_calendar

      @show_open_beds = @trip == current_club.active_trip && !@trip.completed? && @trip.total_bed_spots.positive?
      @open_beds_by_night = @trip.open_bed_spots_by_night if @show_open_beds
    end
  end
end
