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
    grant_trip_unlock(event["data"]["object"]) if event["type"] == "checkout.session.completed"
    head :ok
  end

  private

  # Grant the purchased features once Checkout completes. Idempotent, so a retried webhook is
  # a no-op. The metadata was set by us when creating the session and signed by Stripe, but we
  # still resolve the purchaser through the trip's own club so a stray id can't cross tenants.
  def grant_trip_unlock(session)
    meta = session["metadata"] || {}
    return unless meta["kind"] == "trip_unlock"

    trip = Trip.find_by(id: meta["trip_id"])
    return unless trip

    features = meta["features"].to_s.split(",") & Trip::FEATURES
    return if features.empty?

    purchaser = trip.club.golfers.find_by(id: meta["purchased_by_id"])
    TripUnlock.grant!(
      trip: trip,
      features: features,
      amount_cents: session["amount_total"].to_i,
      session_id: session["id"],
      purchased_by_id: purchaser&.id
    )
  end
end
