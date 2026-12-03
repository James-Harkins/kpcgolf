# Stripe credentials come from the environment (Figaro in dev/test, Fly secrets in prod):
#   STRIPE_SECRET_KEY       the platform secret key (per-trip unlock Checkout runs on it)
#   STRIPE_PUBLISHABLE_KEY  the publishable key (for any client-side use)
#   STRIPE_WEBHOOK_SECRET   the signing secret for the /stripe/webhooks endpoint
# Keys are unset until real test keys are wired in; Stripe calls are stubbed in tests.
Stripe.api_key = ENV["STRIPE_SECRET_KEY"] if ENV["STRIPE_SECRET_KEY"].present?

Rails.application.config.stripe = {
  publishable_key: ENV["STRIPE_PUBLISHABLE_KEY"],
  webhook_secret: ENV["STRIPE_WEBHOOK_SECRET"]
}
