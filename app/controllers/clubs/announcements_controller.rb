module Clubs
  # An owner/admin broadcasts a Markdown message to the whole club. Recipients are
  # strictly this club's golfers; the fan-out runs through BulkMailJob so the compose
  # request returns immediately and never reaches another club's members.
  class AnnouncementsController < BaseController
    before_action :require_admin

    def new
    end

    def create
      subject = params[:subject].to_s.strip
      body    = params[:body].to_s.strip

      if subject.blank? || body.blank?
        flash.now[:alert] = "A subject and a message are both required."
        return render :new, status: :unprocessable_entity
      end

      BulkMailJob.perform_later("announcement", current_club.golfers.ids, subject, body)
      redirect_to club_dashboard_path(current_club), notice: "Your message is on its way to the club."
    end
  end
end
