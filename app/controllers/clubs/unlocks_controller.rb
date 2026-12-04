module Clubs
  # The per-trip paywall: the upsell page shown when a locked premium feature is hit, plus
  # the two ways a trip gets unlocked. Any admin can unlock (the sale is scoped to the acting
  # admin via TripUnlock#purchased_by); every lookup is through current_club.trips so no club
  # can unlock another's trip.
  class UnlocksController < BaseController
    before_action :require_admin
    before_action :require_platform_admin, only: :comp # comping is a platform-operator tool, not self-serve
    before_action :set_trip
    before_action :set_feature

    # Marketing copy for each premium feature, shown on the upsell page.
    FEATURE_COPY = {
      "beds" => {
        title: "Beds",
        tagline: "Deposit-ranked, per-night bed assignment, the KPC moat.",
        bullets: [
          "Priority order by deposit timing and nights booked, tiers and all",
          "Per-night capacity so early-leavers and late-arrivers share a spot",
          "Autofill-by-priority assignment plus a read-only week grid",
          "Houses, bedrooms, and ranked beds, entered once per trip"
        ]
      },
      "tournament" => {
        title: "Tournament",
        tagline: "Balanced teams, round-by-round pairings, and live standings.",
        bullets: [
          "Serpentine team generation that balances every foursome",
          "Captains, per-round pairings, and one-click redraws",
          "Stroke-score entry with prior-trip fallback seeding",
          "A shareable scoreboard that tallies wins as they land"
        ]
      },
      "history" => {
        title: "Trip history and analytics",
        tagline: "Keep every past trip's books, not just this year's.",
        bullets: [
          "Frozen revenue, expenses, and net for each completed trip",
          "The full committee settlement, who paid whom",
          "Per-night attendance for the whole stay",
          "All-time totals across every trip you've run"
        ]
      },
      "email_automation" => {
        title: "Email automation",
        tagline: "Reminders that fill the trip while you do nothing.",
        bullets: [
          "Pre-trip and final-balance notices, timed off the start date",
          "Deposit reminders and a last-day final call",
          "Weekly bed-availability blasts to golfers who haven't signed up",
          "Capacity alerts to the committee when the house fills"
        ]
      },
      "payments" => {
        title: "Card payments",
        tagline: "Let golfers pay their balance by card, straight into your account.",
        bullets: [
          "Golfers pay their balance online; it lands in the ledger automatically",
          "Money goes to the club's own Stripe account, not through KPC",
          "KPC takes nothing; the card fee is the only cost",
          "Venmo and PayPal stay on as the default; cards are a bonus"
        ]
      }
    }.freeze

    def show
      @copy = FEATURE_COPY.fetch(@feature)
    end

    # Start a Stripe Checkout session for this trip's unlock (a single feature, or the whole
    # bundle when ?bundle=1). The webhook grants the TripUnlock rows once payment completes;
    # the metadata it reads is set here and signed by Stripe, so it can't be tampered with.
    def checkout
      return redirect_to unlocked_feature_path, notice: "#{purchase_title} is already unlocked." if fully_unlocked?

      session = Stripe::Checkout::Session.create(
        mode: "payment",
        line_items: [ { quantity: 1, price_data: {
          currency: "usd",
          unit_amount: purchase_amount_cents,
          product_data: { name: "#{purchase_title} · #{@trip.name}" }
        } } ],
        success_url: unlocked_feature_url,
        cancel_url: club_trip_unlock_url(current_club, @trip, @feature),
        client_reference_id: "trip_#{@trip.id}",
        metadata: {
          kind: "trip_unlock",
          trip_id: @trip.id,
          club_id: current_club.id,
          features: purchase_features.join(","),
          purchased_by_id: current_golfer.id
        }
      )
      redirect_to session.url, allow_other_host: true
    rescue Stripe::StripeError => e
      redirect_to club_trip_unlock_path(current_club, @trip, @feature), alert: "Card checkout is unavailable right now: #{e.message}"
    end

    # The non-billing unlock: an admin comps the feature (or whole bundle, ?bundle=1) at no
    # charge, so the moat is usable without live billing. Scoped to the acting admin. Kept
    # separate from the Stripe path above so item 4's real charge slots in cleanly.
    def comp
      purchase_features.each { |feature| comp_feature(feature) }
      redirect_to unlocked_feature_path, notice: "#{purchase_title} unlocked for #{@trip.name}."
    end

    private

    # Comping is a free paywall bypass, so only the platform operator (PLATFORM_ADMIN_EMAILS)
    # may do it; a club owner/admin only ever gets the Stripe checkout path. 404 hides it.
    def require_platform_admin
      raise ActiveRecord::RecordNotFound unless platform_admin?
    end

    # Comp a single feature, routing a club-level feature (history) to the club and a
    # per-trip feature to this trip.
    def comp_feature(feature)
      target = ClubUnlock::FEATURES.include?(feature) ? current_club.club_unlocks : @trip.trip_unlocks
      target.find_or_create_by!(feature: feature) do |unlock|
        unlock.comped = true
        unlock.price_cents = 0
        unlock.purchased_at = Time.current
        unlock.purchased_by = current_golfer
      end
    end

    def set_trip
      @trip = current_club.trips.find(params[:trip_id])
    end

    def set_feature
      @feature = params[:feature].to_s
      raise ActiveRecord::RecordNotFound unless Trip::FEATURES.include?(@feature)
    end

    # A purchase is either the single feature on the upsell page, or the whole bundle.
    def bundle?
      params[:bundle].present?
    end

    def purchase_features
      bundle? ? Trip::FEATURES : [ @feature ]
    end

    def purchase_amount_cents
      bundle? ? TripUnlock::BUNDLE_PRICE : feature_price_cents(@feature)
    end

    # The list price of a single feature, from whichever map owns it.
    def feature_price_cents(feature)
      TripUnlock::PRICES[feature] || ClubUnlock::PRICES.fetch(feature)
    end

    def purchase_title
      bundle? ? "Everything bundle" : FEATURE_COPY.fetch(@feature)[:title]
    end

    def fully_unlocked?
      purchase_features.all? { |feature| @trip.unlocked?(feature) }
    end

    # Where to land after an unlock: straight into the feature the admin was reaching for.
    def unlocked_feature_path
      case @feature
      when "beds"       then club_trip_bed_assignments_path(current_club, @trip)
      when "tournament" then club_trip_tournament_path(current_club, @trip)
      when "history"    then club_previous_trips_path(current_club)
      when "payments"   then club_settings_path(current_club)
      else club_dashboard_path(current_club)
      end
    end

    # Same destination as an absolute URL, for Stripe's success_url.
    def unlocked_feature_url
      case @feature
      when "beds"       then club_trip_bed_assignments_url(current_club, @trip)
      when "tournament" then club_trip_tournament_url(current_club, @trip)
      when "history"    then club_previous_trips_url(current_club)
      when "payments"   then club_settings_url(current_club)
      else club_dashboard_url(current_club)
      end
    end
  end
end
