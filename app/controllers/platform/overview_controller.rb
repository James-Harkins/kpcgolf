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
      @concierge_count = ConciergeInquiry.count

      # The core view: one row per club, most active first. Preload the whole tree so the
      # per-club aggregates (members, trips, signups, dollars) run in Ruby, no N+1.
      @clubs = Club
        .includes(golfers: :account, trips: { golfer_trips: [ :payments, :golfer ] })
        .to_a
        .sort_by { |c| [ -c.total_signups, -c.member_count, -c.created_at.to_i ] }
    end
  end
end
