module Clubs
  # Per-trip photo gallery. Any club member may view; only a member registered for the trip may
  # upload; the uploader or an admin/owner may delete. Every lookup is club-scoped.
  class PhotosController < BaseController
    before_action :set_trip

    def index
      @photos = @trip.trip_photos.includes(:golfer, image_attachment: :blob).newest_first
      @can_upload = registered_for_trip?
    end

    def create
      unless registered_for_trip?
        return redirect_to club_trip_photos_path(current_club, @trip),
                           alert: "Sign up for #{@trip.name} to add photos."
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
  end
end
