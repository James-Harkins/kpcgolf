module Platform
  # Read-only drill-down into one club: its members, trips, and a finances summary built
  # from the same Trip stat methods the club admins see. No mutations, and nothing here
  # relaxes the normal tenant guards for regular users.
  class ClubsController < BaseController
    def show
      # Scoped to real clubs so a demo club's drill-down 404s like the rest of the platform.
      @club = Club.real.includes(golfers: :account).find_by!(slug: params[:id])
      @owner = @club.golfers.detect(&:owner?)
      @golfers = @club.golfers.sort_by { |g| [ role_rank(g), g.display_name.to_s.downcase ] }
      @trips = @club.trips.includes(:trip_financial_summary, :trip_unlocks).order(created_at: :desc)
      @history_unlock = @club.club_unlocks.find_by(feature: "history")
    end

    private

    # Owner first, then admins, then default golfers; alphabetical within each.
    def role_rank(golfer)
      return 0 if golfer.owner?
      return 1 if golfer.admin?

      2
    end
  end
end
