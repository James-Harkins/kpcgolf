class TripUnlock < ApplicationRecord
  belongs_to :trip

  validates :feature, presence: true,
                      inclusion: { in: Trip::FEATURES },
                      uniqueness: { scope: :trip_id }
end
