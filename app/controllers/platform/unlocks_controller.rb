module Platform
  # The one write surface in the platform area: the operator grants or removes no-charge
  # comps for ANY club. A club-level feature (history) routes to the club; a per-trip feature
  # to the given trip. Granting is idempotent and never touches a paid unlock; removal only
  # clears comped rows, so a genuine Stripe purchase can't be revoked here by accident.
  class UnlocksController < BaseController
    before_action :set_club

    def create
      features.each { |feature| grant(feature) }
      redirect_to platform_club_path(@club), notice: "Comped #{summary} for #{@club.name}."
    end

    def destroy
      removed = features.sum { |feature| remove(feature) }
      redirect_to platform_club_path(@club), notice: "Removed #{removed} #{'comp'.pluralize(removed)} for #{@club.name}."
    end

    private

    def set_club
      @club = Club.find_by!(slug: params[:club_id])
    end

    # Either the whole bundle (every gated feature) or a single validated feature.
    def features
      return Trip::FEATURES if params[:bundle].present?

      feature = params[:feature].to_s
      raise ActiveRecord::RecordNotFound unless Trip::FEATURES.include?(feature)

      [ feature ]
    end

    def grant(feature)
      unlock_scope(feature).find_or_create_by!(feature: feature) do |unlock|
        unlock.comped = true
        unlock.price_cents = 0
        unlock.purchased_at = Time.current
      end
    end

    # Only comped rows are removable here; a paid unlock is a billing concern, left alone.
    def remove(feature)
      unlock_scope(feature).where(feature: feature, comped: true).destroy_all.size
    end

    # History is club-level; everything else lives on the trip named by trip_id.
    def unlock_scope(feature)
      return @club.club_unlocks if ClubUnlock::FEATURES.include?(feature)

      trip.trip_unlocks
    end

    def trip
      @trip ||= @club.trips.find(params[:trip_id])
    end

    def summary
      params[:bundle].present? ? "everything" : params[:feature].to_s.humanize.downcase
    end
  end
end
