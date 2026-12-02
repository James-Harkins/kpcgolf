class TripFinancialSummary < ApplicationRecord
  belongs_to :trip

  validates :trip_id, uniqueness: true

  # Net per committee member (surplus is negative), for display.
  def net_per_member
    return 0 if committee_count.zero?

    (net.to_f / committee_count).round
  end
end
