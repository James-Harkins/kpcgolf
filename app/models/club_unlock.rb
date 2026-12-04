class ClubUnlock < ApplicationRecord
  belongs_to :club
  # The admin who bought or comped this unlock. Nullable so a revoked golfer doesn't take
  # the unlock down with them (the club stays unlocked).
  belongs_to :purchased_by, class_name: "Golfer", optional: true

  # Club-level premium features: bought once and permanent for the whole club, not per trip.
  # History is the one such feature (every past trip's books, this year and forever).
  FEATURES = %w[history].freeze

  # One-time, per-club unlock prices in cents. Edit here to reprice.
  PRICES = { "history" => 2900 }.freeze

  validates :feature, presence: true,
                      inclusion: { in: FEATURES },
                      uniqueness: { scope: :club_id }

  # Grant one or more club-level features from a completed purchase, idempotently (a retried
  # webhook finds the existing rows and leaves them alone). The paid amount is split across the
  # granted features, remainder on the first, so the rows sum to exactly what was charged.
  def self.grant!(club:, features:, amount_cents:, session_id: nil, purchased_by_id: nil)
    share = amount_cents / features.size
    remainder = amount_cents % features.size
    club.transaction do
      features.each_with_index do |feature, i|
        club.club_unlocks.find_or_create_by!(feature: feature) do |unlock|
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
