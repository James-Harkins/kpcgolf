module Clubs
  # The club roster: any admin can view it; only the owner can manage it (add a golfer by
  # hand, edit a golfer's profile, change roles / transfer ownership, revoke). Every lookup
  # is scoped through current_club.golfers so no club can touch another's roster.
  class MembersController < BaseController
    before_action :require_admin, only: :index
    before_action :require_owner, except: :index
    before_action :set_member, only: [ :edit, :update, :role, :destroy ]

    def index
      @members = current_club.golfers.includes(:account).to_a
        .sort_by { |g| [ -Golfer.roles[g.role], g.display_name.to_s.downcase ] }
    end

    def new
      @account = Account.new
    end

    # Add a golfer by hand. A brand-new account gets a welcome email with a set-password
    # link; an existing account (already on KPC in another club) is just given membership.
    def create
      email = params.dig(:account, :email).to_s.downcase.strip
      account = Account.find_by(email: email)
      new_account = account.nil?

      if new_account
        account = Account.new(first_name: params.dig(:account, :first_name),
                              last_name: params.dig(:account, :last_name),
                              email: email, password: SecureRandom.hex(24))
        unless account.save
          @account = account
          return render :new, status: :unprocessable_entity
        end
      end

      if current_club.golfers.exists?(account_id: account.id)
        return redirect_to club_members_path(current_club), alert: "#{account.name} is already in the roster."
      end

      current_club.golfers.create!(account: account, role: :default, nickname: params.dig(:member, :nickname).presence)
      GolferMailer.welcome(account, current_club, account.generate_password_reset!).deliver_later if new_account
      redirect_to club_members_path(current_club),
        notice: new_account ? "Added #{account.name}. A welcome email is on the way." : "Added #{account.name} to the roster."
    end

    def edit
    end

    def update
      @member.account.assign_attributes(account_params)
      @member.nickname = params.dig(:member, :nickname).presence
      if @member.account.save && @member.save
        redirect_to club_members_path(current_club), notice: "Updated #{@member.display_name}."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def role
      return redirect_with("You can't change your own role.") if @member == current_golfer

      case params[:role]
      when "owner"
        transfer_ownership_to(@member)
      when "admin", "default"
        change_committee_role(@member, params[:role])
      else
        redirect_with("Unknown role.")
      end
    end

    def destroy
      if @member == current_golfer
        redirect_with("You can't remove yourself.")
      elsif @member.owner?
        redirect_with("You can't remove the club owner.")
      else
        @member.destroy!
        redirect_with("Removed #{@member.display_name} from the club.", :notice)
      end
    end

    private

    def set_member
      @member = current_club.golfers.find(params[:id])
    end

    def account_params
      params.require(:account).permit(:first_name, :last_name, :email)
    end

    # Hand the club off: the new owner is promoted and the current owner steps down to
    # admin in one transaction, so there is always exactly one owner.
    def transfer_ownership_to(member)
      # Promote the new owner before demoting the current one so there is always at
      # least one owner (the last-owner guard would otherwise block the demotion).
      ActiveRecord::Base.transaction do
        member.update!(role: :owner)
        current_golfer.update!(role: :admin)
      end
      redirect_to club_dashboard_path(current_club), notice: "#{member.display_name} is now the club owner."
    end

    def change_committee_role(member, role)
      return redirect_with("Transfer ownership to someone else first.") if member.owner?

      member.update!(role: role)
      redirect_with("#{member.display_name} is now #{role == 'admin' ? 'an admin' : 'a regular golfer'}.", :notice)
    end

    def redirect_with(message, type = :alert)
      redirect_to club_members_path(current_club), flash: { type => message }
    end
  end
end
