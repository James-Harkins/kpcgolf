module Clubs
  # The per-trip paywall: the upsell page shown when a locked premium feature is hit, plus
  # the two ways a trip gets unlocked. Any admin can unlock (the sale is scoped to the acting
  # admin via TripUnlock#purchased_by); every lookup is through current_club.trips so no club
  # can unlock another's trip.
  class UnlocksController < BaseController
    before_action :require_admin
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
      }
    }.freeze

    def show
      @copy = FEATURE_COPY.fetch(@feature)
    end

    # The Stripe seam (step 4). Card checkout isn't built yet, so this is a placeholder that
    # bounces back to the upsell. When billing ships, this action will create a Stripe Checkout
    # session for the OWNER-or-admin and redirect to it; the webhook will create the TripUnlock
    # (comped: false, price_cents: the charge, purchased_by: the buyer). The comp path below is
    # intentionally kept separate so that swap-in is clean.
    def checkout
      redirect_to club_trip_unlock_path(current_club, @trip, @feature),
                  notice: "Card checkout is coming soon. For now an admin can comp this unlock below."
    end

    # The non-billing unlock: an admin comps the feature at no charge while billing is off, so
    # the moat is usable and testable today. Scoped to the acting admin via purchased_by.
    def comp
      @trip.trip_unlocks.find_or_create_by!(feature: @feature) do |unlock|
        unlock.comped = true
        unlock.price_cents = 0
        unlock.purchased_at = Time.current
        unlock.purchased_by = current_golfer
      end
      redirect_to unlocked_feature_path, notice: "#{FEATURE_COPY.fetch(@feature)[:title]} is unlocked for #{@trip.name}."
    end

    private

    def set_trip
      @trip = current_club.trips.find(params[:trip_id])
    end

    def set_feature
      @feature = params[:feature].to_s
      raise ActiveRecord::RecordNotFound unless Trip::FEATURES.include?(@feature)
    end

    # Where to land after an unlock: straight into the feature the admin was reaching for.
    def unlocked_feature_path
      case @feature
      when "beds"       then club_trip_bed_assignments_path(current_club, @trip)
      when "tournament" then club_trip_tournament_path(current_club, @trip)
      when "history"    then club_previous_trips_path(current_club)
      else club_dashboard_path(current_club)
      end
    end
  end
end
