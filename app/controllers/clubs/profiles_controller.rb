module Clubs
  # A golfer's self-service account settings: their login email and legal name (global to the
  # account, so it carries across every club they're in) and this club's nickname. The email
  # change takes effect immediately, validated for format and uniqueness by Account.
  class ProfilesController < BaseController
    def edit
      @account = current_golfer.account
    end

    def update
      @account = current_golfer.account
      @account.assign_attributes(account_params)
      current_golfer.nickname = params.dig(:golfer, :nickname).presence if current_club.uses_nicknames?

      if @account.save && current_golfer.save
        redirect_to club_account_path(current_club), notice: "Your details are updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    private

    def account_params
      params.require(:account).permit(:first_name, :last_name, :email)
    end
  end
end
