module Clubs
  # The treasurer's view: every golfer's cost, what they've paid, and what they owe for a
  # trip, with the payments ledger inline. Admins only.
  class FinancesController < BaseController
    before_action :require_admin

    def index
      @trip = params[:trip_id].present? ? current_club.trips.find(params[:trip_id]) : current_club.active_trip
      @trips = current_club.trips.order(active: :desc, created_at: :desc)
      @golfer_trips = @trip ? @trip.golfer_trips.includes(:golfer, :payments).to_a : []
      @golfer_trips.sort_by! { |gt| gt.golfer.display_name.downcase }

      billable = @golfer_trips.reject { |gt| gt.golfer.admin_or_owner? }
      @registered_count = billable.size
      @collected = billable.sum(&:total_paid)
      @outstanding = billable.sum(&:balance)
    end
  end
end
