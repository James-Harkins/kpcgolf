module Clubs
  # Per-trip photo gallery. Any club member may view; only a member registered for the trip may
  # upload; the uploader or an admin/owner may delete. Every lookup is club-scoped.
  class PhotosController < BaseController
    before_action :set_trip

    def index
      if (reason = photos_blocked_reason)
        return redirect_to club_dashboard_path(current_club), alert: reason
      end

      @photos = @trip.trip_photos.includes(:golfer, image_attachment: :blob).newest_first
    end

    def create
      if (reason = photos_blocked_reason)
        return redirect_to club_dashboard_path(current_club), alert: reason
      end

      photo = @trip.trip_photos.new(golfer: current_golfer, caption: photo_params[:caption])
      photo.image.attach(photo_params[:image]) if photo_params[:image]

      if photo.save
        redirect_to club_trip_photos_path(current_club, @trip), notice: "Photo added."
      else
        redirect_to club_trip_photos_path(current_club, @trip),
                    alert: photo.errors.full_messages.to_sentence
      end
    end

    def destroy
      photo = @trip.trip_photos.find(params[:id])
      unless photo.deletable_by?(current_golfer)
        return redirect_to club_trip_photos_path(current_club, @trip),
                           alert: "You can only delete photos you uploaded."
      end

      photo.destroy
      redirect_to club_trip_photos_path(current_club, @trip), notice: "Photo removed."
    end

    private

    def set_trip
      @trip = current_club.trips.find(params[:trip_id])
    end

    def photo_params
      params.fetch(:trip_photo, {}).permit(:image, :caption)
    end

    def registered_for_trip?
      current_golfer.golfer_trips.exists?(trip_id: @trip.id)
    end

    # Photos are visible and uploadable only from the trip's start date, and only to golfers
    # who signed up for it. Returns the reason to block, or nil when access is allowed.
    def photos_blocked_reason
      return "Photos for #{@trip.name} open once the trip starts." unless @trip.started?
      return "Sign up for #{@trip.name} to see its photos." unless registered_for_trip?

      nil
    end
  end
end
