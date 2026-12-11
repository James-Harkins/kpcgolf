class SessionsController < ApplicationController
  def new
  end

  def create
    account = Account.find_by(email: params[:email].to_s.downcase.strip)
    if account&.authenticate(params[:password])
      unless account.confirmed?
        GolferMailer.confirm_email(account, account.generate_confirmation!).deliver_later
        flash.now[:alert] = "Please confirm your email first. We just sent a fresh confirmation link to #{account.email}."
        return render :new, status: :unprocessable_entity
      end
      log_in(account)
      redirect_to post_auth_path, notice: "Signed in."
    else
      flash.now[:alert] = "Invalid email or password."
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    log_out
    redirect_to root_path, notice: "Signed out."
  end
end
