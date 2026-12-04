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

      recipient_ids = recipient_golfer_ids
      if recipient_ids.empty?
        flash.now[:alert] = "No one is registered for that trip yet."
        return render :new, status: :unprocessable_entity
      end

      BulkMailJob.perform_later("announcement", recipient_ids, subject, body)
      redirect_to club_dashboard_path(current_club), notice: recipient_notice
    end

    private

    # Everyone in the club by default, or just the golfers registered for a chosen active trip.
    # The trip is looked up through current_club so no other club's trip can be targeted.
    def recipient_golfer_ids
      trip = selected_trip
      return trip.golfer_trips.distinct.pluck(:golfer_id) if trip

      current_club.golfers.ids
    end

    def selected_trip
      value = params[:recipients].to_s
      return nil unless value.start_with?("trip_")

      current_club.active_trips.find_by(id: value.delete_prefix("trip_"))
    end

    def recipient_notice
      trip = selected_trip
      return "Your message is on its way to #{trip.name}'s golfers." if trip

      "Your message is on its way to the club."
    end
  end
end
