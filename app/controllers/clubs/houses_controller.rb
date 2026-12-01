module Clubs
  # Houses, bedrooms, and beds for a trip. Owner-only (the structure is set once by the
  # organizer), every lookup scoped through current_club.trips so no club touches another's.
  class HousesController < BaseController
    before_action :require_owner
    before_action :set_trip
    before_action :require_unlock_beds
    before_action :set_house, only: [ :edit, :update, :destroy ]

    def index
      @houses = @trip.houses.includes(bedrooms: :beds).order(:name)
    end

    def new
      @house = @trip.houses.new
    end

    def create
      ActiveRecord::Base.transaction do
        @house = @trip.houses.create!(house_params)
        build_beds(@house, (params[:new_beds] || {}).values)
      end
      redirect_to club_trip_houses_path(current_club, @trip), notice: "House added."
    rescue ActiveRecord::RecordInvalid => e
      redirect_to new_club_trip_house_path(current_club, @trip), alert: e.record.errors.full_messages.to_sentence
    end

    def edit
    end

    def update
      ActiveRecord::Base.transaction do
        @house.update!(house_params)
        update_beds(@house, params[:beds] || {})
        build_beds(@house, (params[:new_beds] || {}).values)
        @house.bedrooms.reload.each { |bedroom| bedroom.destroy if bedroom.beds.reload.empty? }
      end
      redirect_to club_trip_houses_path(current_club, @trip), notice: "House updated."
    rescue ActiveRecord::RecordInvalid => e
      redirect_to edit_club_trip_house_path(current_club, @trip, @house), alert: e.record.errors.full_messages.to_sentence
    end

    def destroy
      @house.destroy
      redirect_to club_trip_houses_path(current_club, @trip), notice: "House removed."
    end

    private

    def set_trip
      @trip = current_club.trips.find(params[:trip_id])
    end

    def set_house
      @house = @trip.houses.find(params[:id])
    end

    def require_unlock_beds
      require_unlock(:beds, club_trip_path(current_club, @trip))
    end

    def house_params
      params.require(:house).permit(:name, :address, :url)
    end

    # Create a bed per submitted row, finding or creating its bedroom by name. Keys are set
    # explicitly (never mass-assigned) so a forged field can't reach the model.
    def build_beds(house, rows)
      rows.each do |attrs|
        next if attrs[:bedroom_name].blank? && attrs[:description].blank?

        bedroom = house.bedrooms.find_or_create_by!(name: attrs[:bedroom_name].to_s.strip)
        bedroom.beds.create!(description: attrs[:description], capacity: attrs[:capacity].to_i, rank: attrs[:rank].to_i)
      end
    end

    def update_beds(house, rows)
      beds = house.beds.where(id: rows.keys).index_by { |bed| bed.id.to_s }
      # Park updated beds on temporary ranks first so a rank swap doesn't clash mid-update.
      Bed.where(id: beds.keys).update_all("rank = rank + 100000")
      rows.each do |id, attrs|
        bed = beds[id]
        next unless bed

        if attrs[:_destroy] == "1"
          bed.destroy
          next
        end
        bedroom = house.bedrooms.find_or_create_by!(name: attrs[:bedroom_name].to_s.strip)
        bed.update!(bedroom: bedroom, description: attrs[:description], capacity: attrs[:capacity].to_i, rank: attrs[:rank].to_i)
      end
    end
  end
end
