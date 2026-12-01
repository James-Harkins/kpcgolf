module Clubs
  # Owner-only membership management: promote/demote between default and admin,
  # transfer ownership, and revoke a membership. Every lookup is scoped through
  # current_club.golfers so no club can touch another's roster.
  class MembersController < BaseController
    before_action :require_owner
    before_action :set_member, only: [ :update, :destroy ]

    def index
      @members = current_club.golfers.includes(:account).to_a
        .sort_by { |g| [ -Golfer.roles[g.role], g.display_name.to_s.downcase ] }
    end

    def update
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

    # Hand the club off: the new owner is promoted and the current owner steps down to
    # admin in one transaction, so there is always exactly one owner.
    def transfer_ownership_to(member)
      ActiveRecord::Base.transaction do
        current_golfer.update!(role: :admin)
        member.update!(role: :owner)
      end
      # The caller is no longer the owner, so send them back to the dashboard.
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
