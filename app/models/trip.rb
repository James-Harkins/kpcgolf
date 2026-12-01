class Trip < ApplicationRecord
  belongs_to :club

  has_many :rounds, dependent: :destroy
  has_many :nights, dependent: :destroy
  has_many :golfer_trips, dependent: :destroy
  has_many :golfers, through: :golfer_trips
  has_many :trip_unlocks, dependent: :destroy
  has_many :houses, dependent: :destroy
  has_many :bedrooms, through: :houses
  has_many :beds, through: :bedrooms
  has_many :tournament_assignments, dependent: :destroy

  belongs_to :captain_a, class_name: "Golfer", optional: true
  belongs_to :captain_b, class_name: "Golfer", optional: true

  validates :name, presence: true

  # Premium features gated behind a per-trip unlock (Phase 4 billing). Expenses/settlement
  # is intentionally NOT here; it's free.
  FEATURES = %w[beds tournament history email_automation].freeze

  def self.monetization_enabled?
    ENV["MONETIZATION_ENABLED"] == "true"
  end

  # The gating seam. While monetization is off, everything is unlocked (free) so adoption
  # isn't blocked; when it's on, a feature needs a TripUnlock row for this trip.
  def unlocked?(feature)
    return true unless self.class.monetization_enabled?

    trip_unlocks.exists?(feature: feature.to_s)
  end

  # Makes this the club's single active trip.
  def activate!
    transaction do
      club.trips.where.not(id: id).update_all(active: false)
      update!(active: true)
    end
  end

  def first_night
    nights.order(:stay_on).first
  end

  # Registration is open once there's an itinerary to sign up for; no manual toggle.
  def registration_open?
    nights.exists? || rounds.exists?
  end

  # The trip's last day: the latest night or round on the calendar.
  def ends_on
    [ nights.maximum(:stay_on), rounds.maximum(:plays_on) ].compact.max
  end

  # A trip can be marked complete once its end date has arrived and it isn't already done.
  def completable?
    ends_on.present? && Date.current >= ends_on && !completed?
  end

  # --- Bed assignment (Phase 2 moat) ---

  # Suggested bed-assignment priority. Sort key: tier (owner/admin first, then deposit
  # met by deadline, met late, not met), then most nights, then earliest deposit, then
  # earliest registration.
  def bed_priority_order
    golfer_trips.includes(:golfer, :payments).sort_by do |golfer_trip|
      [ golfer_trip.bed_priority_tier,
        -golfer_trip.nights_attending,
        golfer_trip.deposit_met_at || golfer_trip.created_at,
        golfer_trip.created_at ]
    end
  end

  # Spots are counted per night, not per golfer: a golfer who leaves early and one who
  # arrives later never share a night, so together they use a single spot. Total spots =
  # sum of bed capacities across the trip's houses.
  def total_bed_spots
    beds.sum(:capacity)
  end

  # A golfer marked reserved_all_week holds their spot every night, attending or not;
  # everyone else holds one only on the nights they attend.
  def open_bed_spots_by_night
    total          = total_bed_spots
    reserved       = golfer_trips.where(reserved_all_week: true)
    reserved_count = reserved.count
    counts = GolferNight.where(night_id: nights.select(:id))
                        .where.not(golfer_id: reserved.select(:golfer_id))
                        .group(:night_id).count
    nights.order(:stay_on).map { |night| [ night, [ total - reserved_count - counts.fetch(night.id, 0), 0 ].max ] }
  end

  # Beds a full-week guest could still take: the tightest night decides. 0 means no bed
  # is open for the whole trip, even if some nights have room.
  def open_bed_spots
    open_bed_spots_by_night.map(&:last).min || 0
  end

  # Most spots open on any single night, for "some nights still have room".
  def open_bed_spots_any_night
    open_bed_spots_by_night.map(&:last).max || 0
  end

  # Nights with every spot taken. Empty until beds have been entered.
  def full_night_ids
    return [] if total_bed_spots.zero?

    open_bed_spots_by_night.select { |_night, open| open.zero? }.map { |night, _open| night.id }
  end
end
