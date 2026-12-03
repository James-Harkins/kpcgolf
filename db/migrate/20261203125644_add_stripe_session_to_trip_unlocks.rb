class AddStripeSessionToTripUnlocks < ActiveRecord::Migration[8.1]
  def change
    # The Stripe Checkout session that paid for this unlock, for tracing a purchase back to
    # Stripe. Null for comped unlocks and for golfers still on the free (monetization off) tier.
    add_column :trip_unlocks, :stripe_checkout_session_id, :string
  end
end
