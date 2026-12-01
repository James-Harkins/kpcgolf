# Builds a GolferTrip and its night/round joins from registration form params.
# Ported from ~/kpc, re-rooted on the club-scoped Golfer/Trip. Only ids that belong
# to the trip are honored, so a forged night_id/round_id can't cross trips.
class GolferTripFacade
  def self.create_new_golfer_trip(golfer, trip, params)
    golfer_trip = GolferTrip.new(golfer: golfer, trip: trip)

    if params[:full_trip]
      trip.nights.each { |night| golfer.golfer_nights.find_or_create_by!(night_id: night.id) }
      trip.rounds.each { |round| golfer.golfer_rounds.find_or_create_by!(round_id: round.id) }
    else
      valid_night_ids = trip.nights.pluck(:id).map(&:to_s)
      valid_round_ids = trip.rounds.pluck(:id).map(&:to_s)
      Array(params[:nights]).select { |n| valid_night_ids.include?(n.to_s) }
                            .each { |n| golfer.golfer_nights.find_or_create_by!(night_id: n) }
      Array(params[:rounds]).select { |r| valid_round_ids.include?(r.to_s) }
                            .each { |r| golfer.golfer_rounds.find_or_create_by!(round_id: r) }
    end

    golfer_trip.is_full_trip = full_trip?(params, trip)
    golfer_trip
  end

  def self.full_trip?(params, trip)
    return true if params[:full_trip]

    trip.nights.any? &&
      (trip.nights.pluck(:id).map(&:to_s) - Array(params[:nights]).map(&:to_s)).empty?
  end
end
