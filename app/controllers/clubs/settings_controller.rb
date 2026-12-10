module Clubs
  # Owner-only club configuration: the treasurer fields that drive payment
  # instructions in mailers, plus the invite link. Strong params are limited to
  # the treasurer fields so slug and invite_token can never be mass-assigned.
  class SettingsController < BaseController
    before_action :require_owner
    before_action :set_admins, only: [ :show, :update ]

    def show
    end

    def update
      if current_club.update(settings_params)
        redirect_to club_settings_path(current_club), notice: "Club settings saved."
      else
        render :show, status: :unprocessable_entity
      end
    end

    def regenerate_invite
      current_club.regenerate_invite_token!
      redirect_to club_settings_path(current_club), notice: "New invite link generated."
    end

    private

    def set_admins
      @admins = current_club.committee.includes(:account).to_a.sort_by { |g| g.display_name.to_s.downcase }
    end

    def settings_params
      params.require(:club).permit(:treasurer_id, :treasurer_venmo, :treasurer_paypal, :uses_nicknames)
    end
  end
end
