class PasswordResetsController < ApplicationController
  def new
  end

  def create
    account = Account.find_by(email: params[:email].to_s.downcase.strip)
    GolferMailer.password_reset(account, account.generate_password_reset!).deliver_later if account
    redirect_to login_path, notice: "If that email has an account, a reset link is on the way."
  end

  def edit
    @account = authorized_account
    redirect_to new_password_reset_path, alert: @reset_error unless @account
  end

  def update
    @account = authorized_account
    return redirect_to(new_password_reset_path, alert: @reset_error) unless @account

    if @account.update(password_params)
      @account.clear_password_reset!
      # Setting a password via the emailed link proves email access, so confirm them too.
      @account.confirm! unless @account.confirmed?
      log_in(@account)
      redirect_to root_path, notice: "Your password is set. You're signed in."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  private

  # Returns the account for a valid token, else nil with @reset_error set to a specific
  # reason. A digest match that fails validity can only be expiry (the stored digest equals
  # the token's hash); no digest match means the link is stale, used, or superseded. Splitting
  # the two makes the message honest and lets a report tell us which actually happened.
  def authorized_account
    token = params[:token].to_s
    account = Account.find_by(reset_digest: Digest::SHA256.hexdigest(token))
    return account if account&.password_reset_valid?(token)

    @reset_error = if account
      "That reset link has expired. Enter your email below to get a fresh one."
    else
      "That reset link is no longer valid; it may have been used already or replaced by a newer one. Enter your email below to get a fresh one."
    end
    nil
  end

  def password_params
    params.require(:account).permit(:password, :password_confirmation)
  end
end
