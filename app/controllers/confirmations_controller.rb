class ConfirmationsController < ApplicationController
  # Confirm an account from the emailed link, then sign it in. An invalid, expired, or
  # already-used link sends the visitor to the resend form rather than leaking which case it was.
  def show
    token = params[:token].to_s
    account = Account.find_by(confirmation_digest: Digest::SHA256.hexdigest(token))

    if account&.confirmation_valid?(token)
      account.confirm!
      log_in(account)
      redirect_to post_auth_path, notice: "Your email is confirmed. You're signed in."
    else
      redirect_to new_confirmation_path,
        alert: "That confirmation link is invalid or has expired. Enter your email below for a fresh one."
    end
  end

  def new
  end

  # Resend a confirmation link. Neutral response (and a no-op for an already-confirmed or
  # unknown email) so it doesn't reveal which addresses have accounts.
  def create
    account = Account.find_by(email: params[:email].to_s.downcase.strip)
    GolferMailer.confirm_email(account, account.generate_confirmation!).deliver_later if account && !account.confirmed?
    redirect_to login_path, notice: "If that email still needs confirming, a new link is on the way."
  end
end
