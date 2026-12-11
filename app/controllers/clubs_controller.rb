class ClubsController < ApplicationController
  before_action :require_account, only: :index

  # The club picker: every club this account belongs to, with a quick link into each.
  # It's where a multi-club golfer lands after signing in.
  def index
    @memberships = current_account.golfers.includes(:club).sort_by { |g| g.club.name.downcase }
  end

  # "Start your club": the public funnel. Creates the account (if new) + club +
  # owner golfer in one transaction, then signs the owner in.
  def new
    @account = current_account || Account.new
    @club = Club.new
  end

  def create
    @account = current_account || Account.new(account_params)
    @account.requires_confirmation = true unless logged_in?
    @club = Club.new(club_params)

    # Honeypot: a hidden field that only bots fill. Reject without creating anything.
    return render :new, status: :unprocessable_entity if params[:company].present?

    ActiveRecord::Base.transaction do
      @account.save! unless @account.persisted?
      @club.save!
      Golfer.create!(account: @account, club: @club, role: :owner)
    end

    if logged_in?
      redirect_to club_dashboard_path(@club), notice: "Your club is live. Let's set up your first trip."
    else
      GolferMailer.confirm_email(@account, @account.generate_confirmation!).deliver_later
      redirect_to login_path, notice: "Your club is created. Check your email to confirm your account, then sign in to set up your first trip."
    end
  rescue ActiveRecord::RecordInvalid
    scrub_email_enumeration(@account)
    flash.now[:alert] = (@account.errors.full_messages + @club.errors.full_messages).to_sentence
    render :new, status: :unprocessable_entity
  end

  private

  def account_params
    params.require(:account).permit(:first_name, :last_name, :email, :password, :password_confirmation)
  end

  def club_params
    params.require(:club).permit(:name)
  end
end
