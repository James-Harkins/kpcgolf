module Clubs
  # A golfer pays their own trip balance by card. The charge is created directly on the club's
  # connected Stripe account (a Connect direct charge), so the money is the club's and KPC takes
  # nothing. The webhook records the Payment once Checkout completes; this only starts it.
  class CardPaymentsController < BaseController
    def create
      # Scoped to the signed-in golfer's own reservations, so no one can pay against another's.
      # (This is a member route on golfer_trips, so the reservation arrives as :id.)
      golfer_trip = current_golfer.golfer_trips.find(params[:id])
      trip = golfer_trip.trip

      reason = unavailable_reason(golfer_trip, trip)
      return redirect_to club_dashboard_path(current_club), alert: reason if reason

      session = Stripe::Checkout::Session.create(
        {
          mode: "payment",
          line_items: [ { quantity: 1, price_data: {
            currency: "usd",
            unit_amount: (golfer_trip.balance * 100).to_i,
            product_data: { name: "#{trip.name} balance" }
          } } ],
          success_url: club_dashboard_url(current_club),
          cancel_url: club_dashboard_url(current_club),
          metadata: {
            kind: "golfer_payment",
            club_id: current_club.id,
            trip_id: trip.id,
            golfer_trip_id: golfer_trip.id
          }
        },
        { stripe_account: current_club.stripe_account_id }
      )
      redirect_to session.url, allow_other_host: true
    rescue Stripe::StripeError => e
      # Keep Stripe's raw message (which can name the connected account id) out of the
      # golfer-facing flash; log it for the operator instead. A rejected or not-yet-chargeable
      # Connect account lands here, so the golfer can still fall back to Venmo/PayPal.
      Rails.logger.error("Card payment start failed on club #{current_club.id}: #{e.class}: #{e.message}")
      redirect_to club_dashboard_path(current_club),
        alert: "Card payment couldn't be started. Please use another payment method or try again later."
    end

    private

    # Why a card payment can't be started, or nil when it can.
    def unavailable_reason(golfer_trip, trip)
      return "Card payments aren't turned on for this club." unless current_club.stripe_connected?
      return "Card payments aren't unlocked for this trip." unless trip.unlocked?("payments")
      return "This trip is settled; card payments are closed." if trip.settled?
      return "Your balance is already paid." unless golfer_trip.balance.positive?

      nil
    end
  end
end
