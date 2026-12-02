module Clubs
  # The treasurer's view: every golfer's cost, what they've paid, and what they owe for a
  # trip, with the payments ledger inline. Admins only.
  class FinancesController < BaseController
    before_action :require_admin

    def index
      @trip = params[:trip_id].present? ? current_club.trips.find(params[:trip_id]) : current_club.active_trip
      @trips = current_club.trips.order(active: :desc, created_at: :desc)
      return unless @trip

      golfer_trips = @trip.golfer_trips.includes(:golfer, :payments).to_a
      @unpaid = golfer_trips.reject(&:is_paid).sort_by { |gt| -gt.balance }
      @paid = golfer_trips.select(&:is_paid).sort_by { |gt| gt.golfer.display_name.downcase }
      @expenses = @trip.expenses.includes(:golfer).order(:id)
      @nights = @trip.nights.order(:stay_on).to_a
      @rounds_by_date = @trip.rounds.index_by(&:plays_on)

      return unless @trip.total_expenses.positive?

      @breakdown = @trip.admin_cost_breakdown
      @settlements = @trip.admin_settlements
    end
  end
end
