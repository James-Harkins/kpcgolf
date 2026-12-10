# Receives Stripe webhook events machine-to-machine. Trust comes from the signature, not a
# session, so it inherits ActionController::Base directly (no browser gate, no CSRF token) and
# verifies every payload against the signing secret before acting on it. The only event it
# cares about so far is a completed per-trip-unlock Checkout.
class StripeWebhooksController < ActionController::Base
  skip_forgery_protection

  def create
    event = Stripe::Webhook.construct_event(
      request.body.read,
      request.env["HTTP_STRIPE_SIGNATURE"],
      Rails.application.config.stripe[:webhook_secret]
    )
  rescue JSON::ParserError, Stripe::SignatureVerificationError
    head :bad_request
  else
    handle_checkout(event["data"]["object"]) if event["type"] == "checkout.session.completed"
    head :ok
  end

  private

  # A completed Checkout is either an admin buying a per-trip unlock, or a golfer paying their
  # balance by card on the club's connected account. The metadata (set by us, signed by Stripe)
  # says which.
  def handle_checkout(session)
    case (session["metadata"] || {})["kind"]
    when "trip_unlock"    then grant_trip_unlock(session)
    when "golfer_payment" then record_golfer_payment(session)
    end
  end

  # Record a card payment into the ledger and recompute the balance. Idempotent via the unique
  # session id, so a retried webhook is a no-op. The golfer_trip is resolved through the club in
  # the metadata, so a stray id can't post a payment onto another club's books.
  def record_golfer_payment(session)
    meta = session["metadata"] || {}
    club = Club.find_by(id: meta["club_id"])
    return unless club

    golfer_trip = club.golfer_trips.find_by(id: meta["golfer_trip_id"])
    return unless golfer_trip

    Payment.find_or_create_by!(stripe_checkout_session_id: session["id"]) do |payment|
      payment.golfer_trip = golfer_trip
      payment.amount = session["amount_total"].to_d / 100
    end
    golfer_trip.recompute_balance!
    golfer_trip.trip.sync_card_fee_expense!
  end

  # Grant the purchased features once Checkout completes. Idempotent, so a retried webhook is
  # a no-op. The metadata was set by us when creating the session and signed by Stripe, but we
  # still resolve the purchaser through the trip's own club so a stray id can't cross tenants.
  def grant_trip_unlock(session)
    meta = session["metadata"] || {}
    return unless meta["kind"] == "trip_unlock"

    trip = Trip.find_by(id: meta["trip_id"])
    return unless trip

    requested = meta["features"].to_s.split(",")
    trip_features = requested & Trip::PER_TRIP_FEATURES
    club_features = requested & ClubUnlock::FEATURES
    return if trip_features.empty? && club_features.empty?

    purchaser_id = trip.club.golfers.find_by(id: meta["purchased_by_id"])&.id
    amount = session["amount_total"].to_i

    # Club-level features (history) bill at their list price; the per-trip features take the rest.
    if club_features.any?
      club_amount = ClubUnlock::PRICES.values_at(*club_features).sum
      ClubUnlock.grant!(club: trip.club, features: club_features, amount_cents: club_amount,
                        session_id: session["id"], purchased_by_id: purchaser_id)
      amount -= club_amount
    end
    if trip_features.any?
      TripUnlock.grant!(trip: trip, features: trip_features, amount_cents: amount,
                        session_id: session["id"], purchased_by_id: purchaser_id)
    end
  end
end
