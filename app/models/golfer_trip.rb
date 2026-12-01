class GolferTrip < ApplicationRecord
  belongs_to :golfer
  belongs_to :trip

  has_many :payments, dependent: :destroy

  validates :golfer_id, uniqueness: { scope: :trip_id }

  # --- Payments ledger (signed amounts; returns/refunds are negative rows) ---

  def total_paid
    payments.sum(:amount)
  end

  # Balance floored at 0 so overpayment never shows negative. Call after any payment change.
  def recompute_balance!
    self.balance = [ cost - total_paid, 0 ].max
    self.is_paid = balance.zero?
    save!
  end

  # Settle the remaining balance with a single payment, then recompute.
  def mark_paid!
    remaining = [ cost - total_paid, 0 ].max
    payments.create!(amount: remaining) if remaining.positive?
    recompute_balance!
  end

  # --- Deposit derivation (ported from ~/kpc GolferTrip) ---

  def deposit_amount
    (cost.to_i / 2.0).ceil
  end

  # The last upward crossing of the deposit threshold. A later refund that drops the net
  # below the deposit un-meets it (returns nil); a re-payment moves the timestamp forward.
  def deposit_met_at
    return created_at if deposit_amount.zero?

    ordered = payments.order(:created_at, :id).to_a
    return nil if ordered.sum(&:amount) < deposit_amount

    running = 0
    met_at = nil
    ordered.each do |payment|
      was_below = running < deposit_amount
      running += payment.amount
      met_at = payment.created_at if was_below && running >= deposit_amount
    end
    met_at
  end

  def deposit_met?
    deposit_met_at.present?
  end

  def deposit_met_by_deadline?
    met_at = deposit_met_at
    return false if met_at.nil?
    return true if trip.deposit_due_date.nil?

    met_at.to_date <= trip.deposit_due_date
  end

  # 0 = owner/admin (always first), 1 = met by deadline, 2 = met late, 3 = not met.
  def bed_priority_tier
    return 0 if golfer.admin_or_owner?
    return 3 unless deposit_met?

    deposit_met_by_deadline? ? 1 : 2
  end

  # --- Per-night occupancy (bed capacity, Phase 2) ---

  def occupied_night_ids
    return trip.nights.pluck(:id) if reserved_all_week?

    golfer.golfer_nights.joins(:night).where(nights: { trip_id: trip_id }).pluck(:night_id)
  end

  def nights_attending
    golfer.nights.where(trip_id: trip_id).count
  end

  def rounds_playing
    golfer.rounds.where(trip_id: trip_id).count
  end

  # Max, over all nights, of how many of the given golfer_trips occupy that night.
  def self.peak_night_load(golfer_trips)
    load = Hash.new(0)
    golfer_trips.each { |gt| gt.occupied_night_ids.each { |nid| load[nid] += 1 } }
    load.values.max.to_i
  end
end
