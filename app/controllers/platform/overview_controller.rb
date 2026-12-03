module Platform
  # Top-line platform vitals for the operator: clubs, captured emails (accounts),
  # memberships, trips, and signups, with a 30-day growth count on the figures that
  # track the "build the list" thesis. Read-only counts, no charts.
  class OverviewController < BaseController
    def index
      since = 30.days.ago

      @clubs_total     = Club.count
      @clubs_new       = Club.where(created_at: since..).count
      @accounts_total  = Account.count
      @accounts_new    = Account.where(created_at: since..).count
      @golfers_total   = Golfer.count
      @trips_total     = Trip.count
      @trips_active    = Trip.where(active: true, completed: false).count
      @trips_completed = Trip.where(completed: true).count
      @signups_total   = GolferTrip.count
      @signups_new     = GolferTrip.where(created_at: since..).count
    end
  end
end
