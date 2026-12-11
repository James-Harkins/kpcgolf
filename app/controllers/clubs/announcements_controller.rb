module Clubs
  # The owner broadcasts a Markdown message to the whole club. Recipients are strictly this
  # club's golfers; the fan-out runs through BulkMailJob so the compose request returns
  # immediately and never reaches another club's members.
  class AnnouncementsController < BaseController
    before_action :require_owner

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
        flash.now[:alert] = empty_recipients_message
        return render :new, status: :unprocessable_entity
      end

      BulkMailJob.perform_later("announcement", recipient_ids, subject, body)
      redirect_to club_dashboard_path(current_club), notice: recipient_notice(recipient_ids.size)
    end

    private

    # Everyone in the club by default, the golfers registered for a chosen active trip, or a
    # hand-picked set of golfers. Every branch resolves through current_club, so no other club's
    # trip or golfer can ever be targeted.
    def recipient_golfer_ids
      return individual_recipient_ids if individual?

      trip = selected_trip
      return trip.golfer_trips.distinct.pluck(:golfer_id) if trip

      current_club.golfers.ids
    end

    def individual?
      params[:recipients].to_s == "individual"
    end

    # Scoped to this club's golfers, so a forged id from another club is simply dropped.
    def individual_recipient_ids
      current_club.golfers.where(id: Array(params[:individual_ids])).ids
    end

    def selected_trip
      value = params[:recipients].to_s
      return nil unless value.start_with?("trip_")

      current_club.active_trips.find_by(id: value.delete_prefix("trip_"))
    end

    def empty_recipients_message
      return "Pick at least one golfer to message." if individual?
      return "No one is registered for that trip yet." if selected_trip

      "There's no one in the club to message yet."
    end

    def recipient_notice(count)
      return "Your message is on its way to #{count} #{'golfer'.pluralize(count)}." if individual?

      trip = selected_trip
      return "Your message is on its way to #{trip.name}'s golfers." if trip

      "Your message is on its way to the club."
    end
  end
end
