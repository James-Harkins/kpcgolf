module Platform
  # Top-line platform vitals for the operator: clubs, captured emails (accounts),
  # memberships, trips, and signups, with a 30-day growth count on the figures that
  # track the "build the list" thesis. Read-only counts, no charts.
  class OverviewController < BaseController
    def index
      since = 30.days.ago
      # Demo clubs (reserved-domain owners) and reserved-domain accounts are test data and
      # stay out of the operator view. See ReservedDomain / the `real` model scopes.
      real_club_ids = Club.real.select(:id)
      real_trips    = Trip.where(club_id: real_club_ids)

      @clubs_total     = Club.real.count
      @clubs_new       = Club.real.where(created_at: since..).count
      @accounts_total  = Account.real.count
      @accounts_new    = Account.real.where(created_at: since..).count
      @golfers_total   = Golfer.where(club_id: real_club_ids).count
      @trips_total     = real_trips.count
      @trips_active    = real_trips.where(active: true, completed: false).count
      @trips_completed = real_trips.where(completed: true).count
      @signups_total   = GolferTrip.where(trip_id: real_trips.select(:id)).count
      @signups_new     = GolferTrip.where(trip_id: real_trips.select(:id)).where(created_at: since..).count
      @concierge_count = ConciergeInquiry.real.count
      @concierge_open  = ConciergeInquiry.real.where(status: ConciergeInquiry::OPEN_STATUSES).count

      # The core view: one row per club, most active first. Preload the whole tree so the
      # per-club aggregates (members, trips, signups, dollars) run in Ruby, no N+1.
      @clubs = Club.real
        .includes(golfers: :account, trips: { golfer_trips: [ :payments, :golfer ] })
        .to_a
        .sort_by { |c| [ -c.total_signups, -c.member_count, -c.created_at.to_i ] }
    end
  end
end
