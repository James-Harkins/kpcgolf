class SessionsController < ApplicationController
  def new
  end

  def create
    account = Account.find_by(email: params[:email].to_s.downcase.strip)
    if account&.authenticate(params[:password])
      log_in(account)
      redirect_to after_login_path(account), notice: "Signed in."
    else
      flash.now[:alert] = "Invalid email or password."
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    log_out
    redirect_to root_path, notice: "Signed out."
  end

  private

  def after_login_path(account)
    club = account.clubs.first
    club ? club_dashboard_path(club) : root_path
  end
end
