class AddStripeConnectFields < ActiveRecord::Migration[8.1]
  def change
    # The club's connected Stripe account (Connect Standard). Opt-in per club; nil means the
    # club takes manual Venmo/PayPal only. charges_enabled tracks whether onboarding finished.
    add_column :clubs, :stripe_account_id, :string
    add_column :clubs, :stripe_charges_enabled, :boolean, default: false, null: false

    # The Checkout session behind a card payment, for idempotency (a retried webhook finds the
    # row) and tracing. Null for manual Venmo/PayPal payments and returns.
    add_column :payments, :stripe_checkout_session_id, :string
    add_index :payments, :stripe_checkout_session_id, unique: true, where: "stripe_checkout_session_id IS NOT NULL"
  end
end
