module Clubs
  # Bed assignment: the priority table with per-bed slot dropdowns (index), the full-replace
  # save (update), and the read-only week grid. Admin-only; golfers never see beds. Every
  # lookup is scoped through current_club.trips / the trip's own beds and golfer_trips.
  class BedAssignmentsController < BaseController
    before_action :require_admin
    before_action :set_trip
    before_action :require_unlock_beds

    def index
      @priority = @trip.bed_priority_order
      @houses = @trip.houses.includes(bedrooms: { beds: { golfer_trips: :golfer } }).order(:name)
    end

    # Full-replace assignment in one transaction: clear everything, re-apply reserved-all-week,
    # then drop each golfer into their bed. Rejected whole on a duplicate golfer or over capacity.
    def update
      assignments = {}
      params.fetch(:beds, {}).each { |bed_id, golfer_trip_ids| assignments[bed_id] = Array(golfer_trip_ids).reject(&:blank?) }
      chosen = assignments.values.flatten

      if chosen.length != chosen.uniq.length
        return redirect_to(index_path, alert: "The same golfer was assigned to more than one bed. No changes were saved.")
      end

      apply_assignments(assignments)
      redirect_to index_path, notice: "Bed assignments saved."
    rescue ActiveRecord::RecordInvalid => e
      redirect_to index_path, alert: "#{e.record.errors.full_messages.to_sentence}. No changes were saved."
    end

    # Read-only grid of every bed across the stay. A reserved golfer holds their bed on nights
    # they're away (shown "away"); otherwise an empty night shows "open".
    def week
      @nights = @trip.nights.order(:stay_on).to_a
      @houses = @trip.houses.includes(bedrooms: { beds: { golfer_trips: :golfer } }).order(:name)
      attending = GolferNight.where(night_id: @nights.map(&:id)).pluck(:golfer_id, :night_id)
      @attending = attending.to_set
      @attending_by_night = attending.group_by(&:last).transform_values(&:count)
      @unassigned = @trip.golfer_trips.where(bed_id: nil).includes(:golfer).sort_by { |gt| gt.golfer.display_name.to_s }
      @total_spots = @trip.total_bed_spots
      @slot_grids = @houses.flat_map { |house| house.bedrooms.flat_map(&:beds) }.index_by(&:id).transform_values { |bed| slot_grid(bed) }
    end

    private

    def set_trip
      @trip = current_club.trips.find(params[:trip_id])
    end

    def require_unlock_beds
      require_unlock(:beds)
    end

    def index_path
      club_trip_bed_assignments_path(current_club, @trip)
    end

    def apply_assignments(assignments)
      GolferTrip.transaction do
        @trip.golfer_trips.update_all(bed_id: nil, reserved_all_week: false)
        @trip.golfer_trips.where(id: Array(params[:reserved_all_week])).update_all(reserved_all_week: true)
        # Always hold a bed all week for golfers staying every night and for the committee
        # (owners/admins hold their spot even when they only attend part of the week).
        @trip.golfer_trips.where(is_full_trip: true).update_all(reserved_all_week: true)
        @trip.golfer_trips.joins(:golfer)
             .where(golfers: { role: [ Golfer.roles[:admin], Golfer.roles[:owner] ] })
             .update_all(reserved_all_week: true)
        assignments.each do |bed_id, golfer_trip_ids|
          bed = @trip.beds.find(bed_id)
          golfer_trip_ids.each { |golfer_trip_id| @trip.golfer_trips.find(golfer_trip_id).update!(bed: bed) }
        end
      end
    end

    # One hash per sleeping slot of the bed: night_id => the golfer_trip in it that night.
    # Golfers whose nights don't overlap (or who are away and not reserved) share a slot.
    def slot_grid(bed)
      slots = Array.new(bed.capacity) { {} }
      bed.golfer_trips.sort_by(&:id).each do |golfer_trip|
        held = @nights.select { |night| golfer_trip.reserved_all_week? || @attending.include?([ golfer_trip.golfer_id, night.id ]) }.map(&:id)
        slot = slots.find { |taken| (taken.keys & held).empty? }
        held.each { |night_id| slot[night_id] = golfer_trip } if slot
      end
      slots
    end
  end
end
