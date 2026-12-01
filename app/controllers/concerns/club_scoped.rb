# Resolves the current club from the /c/:club_slug route segment and the
# current account's membership in it. This is the tenant-isolation seam: every
# club-scoped controller includes it, and all tenant-owned lookups must go
# through current_club.* associations (never a bare Model.find) so no club can
# ever reach another club's records.
module ClubScoped
  extend ActiveSupport::Concern

  included do
    before_action :require_account
    before_action :set_current_club
    before_action :require_club_member
    helper_method :current_club, :current_golfer
  end

  private

  def set_current_club
    @current_club = Club.find_by!(slug: params[:club_slug])
  end

  def current_club
    @current_club
  end

  def current_golfer
    return nil unless current_account && @current_club

    @current_golfer ||= current_account.golfers.find_by(club: @current_club)
  end

  # A logged-in account with no membership in this club gets a 404; we don't
  # reveal that the club exists.
  def require_club_member
    return if current_golfer.present?

    raise ActiveRecord::RecordNotFound
  end

  def require_admin
    return if current_golfer&.admin_or_owner?

    redirect_to club_dashboard_path(@current_club), alert: "That area is for club admins."
  end

  def require_owner
    return if current_golfer&.owner?

    redirect_to club_dashboard_path(@current_club), alert: "Only the club owner can do that."
  end

  # The monetization seam. While MONETIZATION_ENABLED is off (current state), every trip
  # is unlocked so premium features are free and adoption isn't blocked. When it's on, a
  # trip without the unlock is bounced to an upsell. @trip must already be set.
  def require_unlock(feature, redirect_path = club_dashboard_path(@current_club))
    return if @trip&.unlocked?(feature)

    redirect_to redirect_path, alert: "#{feature.to_s.humanize} is a premium feature for this trip."
  end
end
