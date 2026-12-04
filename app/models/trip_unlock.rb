class TripUnlock < ApplicationRecord
  belongs_to :trip
  # The admin who bought or comped this unlock. Nullable so a revoked golfer doesn't
  # take the unlock down with them (the trip stays unlocked).
  belongs_to :purchased_by, class_name: "Golfer", optional: true

  validates :feature, presence: true,
                      inclusion: { in: Trip::PER_TRIP_FEATURES },
                      uniqueness: { scope: :trip_id }

  # One-time, per-trip unlock prices in cents. The discounted BUNDLE unlocks everything for a
  # trip (these four) plus the club's permanent history unlock (see ClubUnlock). These are
  # KPC's prices to club admins, the same across every club; edit them here to reprice.
  PRICES = { "beds" => 2900, "tournament" => 1900, "email_automation" => 1500, "payments" => 2500 }.freeze
  BUNDLE_PRICE = 9900

  def self.bundle_savings_cents
    (PRICES.values.sum + ClubUnlock::PRICES.values.sum) - BUNDLE_PRICE
  end

  # Grant one or more features to a trip from a completed purchase, idempotently (a retried
  # webhook finds the existing rows and leaves them alone). The paid amount is split across
  # the granted features, remainder on the first, so the rows sum to exactly what was charged.
  def self.grant!(trip:, features:, amount_cents:, session_id: nil, purchased_by_id: nil)
    share = amount_cents / features.size
    remainder = amount_cents % features.size
    trip.transaction do
      features.each_with_index do |feature, i|
        trip.trip_unlocks.find_or_create_by!(feature: feature) do |unlock|
          unlock.comped = false
          unlock.price_cents = share + (i.zero? ? remainder : 0)
          unlock.purchased_at = Time.current
          unlock.purchased_by_id = purchased_by_id
          unlock.stripe_checkout_session_id = session_id
        end
      end
    end
  end
end
