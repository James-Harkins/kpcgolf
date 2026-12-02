module Clubs
  # Joining a club via its invite token. This is the one club-scoped controller that
  # can't require an existing membership (that's what it creates), so it opts out of
  # require_account / require_club_member while still resolving current_club by slug
  # (bad slug => 404) so tenant isolation holds.
  class MembershipsController < BaseController
    skip_before_action :require_account, :require_club_member

    def new
      if current_golfer
        redirect_to post_join_path, notice: "You're already in #{current_club.name}."
        return
      end
      @valid_invite = valid_token?
      @account = Account.new
    end

    def create
      unless valid_token?
        @valid_invite = false
        @account = Account.new
        return render :new, status: :unprocessable_entity
      end

      current_account ? join_existing_account : join_new_account
    end

    private

    def valid_token?
      params[:token].present? && params[:token] == current_club.invite_token
    end

    def join_existing_account
      if current_account.golfers.exists?(club: current_club)
        redirect_to post_join_path, notice: "You're already in #{current_club.name}."
      else
        current_account.golfers.create!(membership_attrs)
        redirect_to post_join_path, notice: "Welcome to #{current_club.name}."
      end
    end

    def join_new_account
      @account = Account.new(account_params)
      if @account.save
        @account.golfers.create!(membership_attrs)
        log_in(@account)
        redirect_to post_join_path, notice: "Welcome to #{current_club.name}."
      else
        scrub_email_enumeration(@account)
        @valid_invite = true
        render :new, status: :unprocessable_entity
      end
    end

    def membership_attrs
      { club: current_club, role: :default, nickname: params[:nickname].presence }
    end

    # After joining, drop the golfer straight into trip registration if a trip is open;
    # otherwise the dashboard.
    def post_join_path
      trip = current_club.active_trip
      if trip&.registration_open?
        club_register_path(current_club)
      else
        club_dashboard_path(current_club)
      end
    end

    def account_params
      params.require(:account).permit(:first_name, :last_name, :email, :password, :password_confirmation)
    end
  end
end
