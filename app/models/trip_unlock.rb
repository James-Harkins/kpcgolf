class TripUnlock < ApplicationRecord
  belongs_to :trip
  # The admin who bought or comped this unlock. Nullable so a revoked golfer doesn't
  # take the unlock down with them (the trip stays unlocked).
  belongs_to :purchased_by, class_name: "Golfer", optional: true

  validates :feature, presence: true,
                      inclusion: { in: Trip::FEATURES },
                      uniqueness: { scope: :trip_id }
end
