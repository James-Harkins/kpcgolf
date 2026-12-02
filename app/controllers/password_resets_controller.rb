class PasswordResetsController < ApplicationController
  def new
  end

  def create
    account = Account.find_by(email: params[:email].to_s.downcase.strip)
    GolferMailer.password_reset(account, account.generate_password_reset!).deliver_later if account
    redirect_to login_path, notice: "If that email has an account, a reset link is on the way."
  end

  def edit
    @account = find_by_token
    redirect_to login_path, alert: "That link is invalid or has expired." unless @account
  end

  def update
    @account = find_by_token
    return redirect_to(login_path, alert: "That link is invalid or has expired.") unless @account

    if @account.update(password_params)
      @account.clear_password_reset!
      log_in(@account)
      redirect_to root_path, notice: "Your password is set. You're signed in."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  private

  def find_by_token
    token = params[:token].to_s
    account = Account.find_by(reset_digest: Digest::SHA256.hexdigest(token))
    account if account&.password_reset_valid?(token)
  end

  def password_params
    params.require(:account).permit(:password, :password_confirmation)
  end
end
