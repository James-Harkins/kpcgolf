class Trip < ApplicationRecord
  belongs_to :club

  has_many :rounds, dependent: :destroy
  has_many :nights, dependent: :destroy
  has_many :golfer_trips, dependent: :destroy
  has_many :golfers, through: :golfer_trips
  has_many :trip_unlocks, dependent: :destroy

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
end
