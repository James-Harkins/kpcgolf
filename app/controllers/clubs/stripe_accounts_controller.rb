module Clubs
  # The club's opt-in Stripe Connect (Standard) onboarding, run from Settings by the owner.
  # Connecting lets golfers pay their balance by card; the money lands in the club's own
  # account (direct charges) and KPC never touches it. Manual Venmo/PayPal stays the default.
  class StripeAccountsController < BaseController
    before_action :require_owner

    # Start (or resume) onboarding: ensure the club has a connected account, then hand the
    # owner a hosted onboarding link for it.
    def create
      account_id = current_club.stripe_account_id
      account_id ||= Stripe::Account.create(type: "standard").id

      link = Stripe::AccountLink.create(
        account: account_id,
        refresh_url: club_refresh_stripe_url(current_club),
        return_url: club_stripe_return_url(current_club),
        type: "account_onboarding"
      )
      current_club.update!(stripe_account_id: account_id)
      redirect_to link.url, allow_other_host: true
    rescue Stripe::StripeError => e
      redirect_to club_settings_path(current_club), alert: "Could not start Stripe onboarding: #{e.message}"
    end

    # The onboarding link expired before it was used; just mint a fresh one.
    def refresh
      create
    end

    # Stripe sends the owner back here when onboarding finishes. Re-check the account and record
    # whether it can take charges yet (onboarding can still be pending verification).
    def return_from_stripe
      if current_club.stripe_account_id.present?
        account = Stripe::Account.retrieve(current_club.stripe_account_id)
        current_club.update!(stripe_charges_enabled: account.charges_enabled)
      end
      redirect_to club_settings_path(current_club), notice: stripe_status_notice
    rescue Stripe::StripeError => e
      redirect_to club_settings_path(current_club), alert: "Could not confirm your Stripe account: #{e.message}"
    end

    # Stop taking card payments. We unlink the account rather than delete it on Stripe's side.
    def disconnect
      current_club.update!(stripe_account_id: nil, stripe_charges_enabled: false)
      redirect_to club_settings_path(current_club), notice: "Card payments turned off. Venmo and PayPal still work."
    end

    private

    def stripe_status_notice
      if current_club.stripe_charges_enabled?
        "Stripe is connected. Golfers can pay by card on trips with card payments unlocked."
      else
        "Stripe onboarding isn't finished yet. Golfers can't pay by card until it is."
      end
    end
  end
end
