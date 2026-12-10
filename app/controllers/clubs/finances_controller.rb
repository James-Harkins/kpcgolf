module Clubs
  # The treasurer's view: every golfer's cost, what they've paid, and what they owe for a
  # trip, with the payments ledger inline. Admins only.
  class FinancesController < BaseController
    before_action :require_admin

    def index
      @trip = current_club.trips.find(params[:trip_id]) if params[:trip_id].present?
      return unless @trip

      # On KPC trips owners/admins ride free and square up via the committee settlement, so
      # only paying (default) golfers appear in the paid/unpaid lists. On even_split trips
      # everyone owes the equal share, so the committee is listed too.
      golfer_trips = @trip.golfer_trips.includes(:golfer, :payments)
      paying = @trip.even_split? ? golfer_trips.to_a : golfer_trips.reject { |gt| gt.golfer.admin_or_owner? }
      @unpaid = paying.reject(&:is_paid).sort_by { |gt| -gt.balance }
      @paid = paying.select(&:is_paid).sort_by { |gt| gt.golfer.display_name.downcase }
      @expenses = @trip.expenses.includes(:golfer).order(amount: :desc, id: :asc)
      # The treasurer's payment log: every golfer payment on this trip, most recent first.
      @payments = Payment.where(golfer_trip_id: @trip.golfer_trips.select(:id))
        .includes(golfer_trip: { golfer: :account }).order(created_at: :desc, id: :desc)
      @golfer_count = @trip.golfers.count
      @committee_count = @trip.golfers.where(role: [ :admin, :owner ]).count
      @nights = @trip.nights.order(:stay_on).to_a
      @rounds_by_date = @trip.rounds.index_by(&:plays_on)
      # Dates the house is full, so cards can flag golfers arranging their own lodging
      # without recomputing full_night_ids per golfer.
      @full_night_dates = @trip.nights.where(id: @trip.full_night_ids).pluck(:stay_on)

      # The settlement only renders once the books are finalized (which can only happen after
      # the trip is over). Until then the finances page shows a placeholder. KPC trips settle
      # the committee; even_split trips settle the whole roster club-wide.
      return unless @trip.settled?

      if @trip.even_split?
        @breakdown = @trip.even_split_breakdown
        @settlements = @trip.even_split_settlement
      else
        @breakdown = @trip.admin_cost_breakdown
        @settlements = @trip.admin_settlements
      end
    end
  end
end
