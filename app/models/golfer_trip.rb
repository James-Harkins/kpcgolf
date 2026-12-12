class GolferTrip < ApplicationRecord
  belongs_to :golfer
  belongs_to :trip
  belongs_to :bed, optional: true

  has_many :payments, dependent: :destroy

  # KPC cost adjustments (discount or surcharge) are capped at this magnitude, so a fat-finger
  # entry can't wreck the books. A discount can never push the net cost below zero.
  MAX_COST_ADJUSTMENT = 2000

  # Manual trips carry the whole per-head cost in cost_adjustment (base is 0), so they need a
  # far higher ceiling than the KPC fat-finger guard.
  MAX_MANUAL_COST = 10_000

  validates :golfer_id, uniqueness: { scope: :trip_id }
  validates :cost, numericality: { greater_than_or_equal_to: 0 }
  validates :cost_adjustment, numericality: {
    greater_than_or_equal_to: :min_cost_adjustment, less_than_or_equal_to: :max_cost_adjustment }
  validates :adjustment_note, presence: true, if: -> { !cost_adjustment.to_d.zero? }

  # Only re-check bed invariants when the assignment actually changes.
  validate :bed_capacity_not_exceeded, if: -> { bed_id.present? && will_save_change_to_bed_id? }
  validate :bed_belongs_to_same_trip,  if: -> { bed_id.present? && will_save_change_to_bed_id? }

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

  # The single pricing seam. Resets the golfer's cached associations, derives cost from the
  # trip's planning_format, then recomputes the balance. Called on self-signup and whenever an
  # admin edits the reservation's nights/rounds, so everything downstream (balance, deposit,
  # beds, revenue, settlement) just reads the cost this sets.
  def reprice!
    golfer.golfer_nights.reset
    golfer.golfer_rounds.reset
    golfer.golfer_trips.reset
    case trip.planning_format
    when "manual"
      reprice_manual
    when "even_split"
      reprice_even_split
    else
      reprice_kpc
    end
    recompute_balance!
  end

  # The itinerary cost before any manual adjustment.
  def base_cost
    cost - cost_adjustment
  end

  def adjusted?
    !cost_adjustment.to_d.zero?
  end

  # Apply an owner/admin discount (negative) or surcharge (positive) on top of the base cost,
  # with a reason, and recompute the balance. Returns false (with errors) when the amount is
  # out of bounds or would push the net cost below zero. Flows into the committee settlement.
  def adjust_cost(adjustment:, note:)
    adjustment = adjustment.to_s.to_d
    self.cost = base_cost + adjustment
    self.cost_adjustment = adjustment
    self.adjustment_note = adjustment.zero? ? nil : note.to_s.strip.presence
    self.balance = [ cost - total_paid, 0 ].max
    self.is_paid = balance.zero?
    save
  end

  # Settle the remaining balance with a single payment, then recompute.
  def mark_paid!
    remaining = [ cost - total_paid, 0 ].max
    payments.create!(amount: remaining) if remaining.positive?
    recompute_balance!
  end

  # --- Deposit derivation (ported from ~/kpc GolferTrip) ---

  def deposit_amount
    (cost.to_d / 2).ceil(2)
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

  # Nights this golfer plays that day's round but has no bed in the full house, so they're
  # arranging their own lodging. Returns the dates, sorted. Pass the trip's full-night dates
  # to avoid recomputing them per golfer when scanning a whole trip.
  def self_lodging_dates(full_dates = nil)
    return [] if reserved_all_week?

    full_dates = (full_dates || trip.nights.where(id: trip.full_night_ids).pluck(:stay_on)).to_set
    return [] if full_dates.empty?

    attending = golfer.nights.where(trip_id: trip_id).pluck(:stay_on).to_set
    golfer.rounds.where(trip_id: trip_id).filter_map(&:plays_on).uniq
          .select { |date| full_dates.include?(date) && !attending.include?(date) }
          .sort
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

  # --- Career history (read-only per-trip pieces for the career page) ---

  # The golfer's played rounds on this trip, each with its score, ordered by play date.
  def round_results
    golfer.golfer_rounds
          .joins(:round)
          .where(rounds: { trip_id: trip_id })
          .includes(:round)
          .to_a
          .sort_by { |gr| [ gr.round.plays_on || Date.new(0), gr.round_id ] }
  end

  def tournament_participant?
    golfer.tournament_assignments.where(trip_id: trip_id).exists?
  end

  # Distinct team letter(s) the golfer was drawn onto for this trip's tournament.
  def tournament_teams
    golfer.tournament_assignments.where(trip_id: trip_id).distinct.pluck(:team).sort
  end

  # Per-tournament-round outcome for the golfer: their team, the recorded result, and whether
  # that's a win/loss/tie for them (outcome nil when no result is entered for the round yet).
  def tournament_outcomes
    assignments = golfer.tournament_assignments.where(trip_id: trip_id).includes(:round).to_a
    return [] if assignments.empty?

    results = TournamentMatchupResult.where(round_id: assignments.map(&:round_id))
                                     .index_by { |r| [ r.round_id, r.matchup_group ] }
    assignments.sort_by { |a| [ a.round.plays_on || Date.new(0), a.round_id ] }.map do |a|
      result = results[[ a.round_id, a.matchup_group ]]&.result
      { round: a.round, team: a.team, match_type: a.match_type, result: result,
        outcome: tournament_outcome_for(a.team, result) }
    end
  end

  def tournament_points
    tournament_outcomes.sum { |o| o[:outcome] == :win ? 1.0 : (o[:outcome] == :tie ? 0.5 : 0.0) }
  end

  def tournament_record
    outcomes = tournament_outcomes.map { |o| o[:outcome] }
    { wins: outcomes.count(:win), losses: outcomes.count(:loss), ties: outcomes.count(:tie) }
  end

  # "House · Bedroom · bed description" for the golfer's assigned bed, or nil when unassigned.
  def bed_label
    return nil if bed.nil?

    [ bed.house&.name, bed.bedroom&.name, bed.description ].compact_blank.join(" · ").presence
  end

  # --- Calendar export (the golfer's own itinerary for this trip as an .ics file) ---

  def ics_filename
    "#{trip.name.parameterize.presence || "trip"}-itinerary.ics"
  end

  # An iCalendar document with one event per round the golfer plays (timed when the tee time
  # parses, all-day otherwise) and one all-day event per night they stay. Hand-built so there's
  # no new dependency; text fields are escaped per RFC 5545.
  def to_ics
    lines = [ "BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//KPC Golf//Trip Itinerary//EN",
              "CALSCALE:GREGORIAN", "METHOD:PUBLISH" ]
    lines.concat(ics_round_events)
    lines.concat(ics_night_events)
    lines << "END:VCALENDAR"
    "#{lines.join("\r\n")}\r\n"
  end

  private

  def tournament_outcome_for(team, result)
    return nil if result.nil?
    return :tie if result == "tie"

    result == team ? :win : :loss
  end

  def ics_round_events
    golfer.rounds.where(trip_id: trip_id).order(:plays_on).includes(:course).flat_map do |round|
      next [] if round.plays_on.nil?

      summary = [ round.course&.name.presence || "Golf round", trip.name ].join(" · ")
      summary += " (tee #{round.tee_time})" if round.tee_time.present?
      event = [ "BEGIN:VEVENT", "UID:trip-#{trip_id}-round-#{round.id}-golfer-#{golfer_id}@kpc.golf",
                "DTSTAMP:#{ics_stamp}" ]
      event.concat(ics_dates(round.plays_on, ics_tee_time(round)))
      event << "SUMMARY:#{ics_escape(summary)}"
      event << "LOCATION:#{ics_escape(round.course.address)}" if round.course&.address.present?
      event << "END:VEVENT"
      event
    end
  end

  def ics_night_events
    golfer.nights.where(trip_id: trip_id).order(:stay_on).flat_map do |night|
      next [] if night.stay_on.nil?

      [ "BEGIN:VEVENT", "UID:trip-#{trip_id}-night-#{night.id}-golfer-#{golfer_id}@kpc.golf",
        "DTSTAMP:#{ics_stamp}",
        "DTSTART;VALUE=DATE:#{night.stay_on.strftime("%Y%m%d")}",
        "DTEND;VALUE=DATE:#{(night.stay_on + 1).strftime("%Y%m%d")}",
        "SUMMARY:#{ics_escape("Night · #{trip.name}")}",
        "END:VEVENT" ]
    end
  end

  # DTSTART/DTEND for a round: a four-hour timed block when the tee time parses (floating local
  # time, so a calendar shows it in the viewer's zone), otherwise an all-day event.
  def ics_dates(date, start_time)
    if start_time
      [ "DTSTART:#{start_time.strftime("%Y%m%dT%H%M%S")}",
        "DTEND:#{(start_time + 4.hours).strftime("%Y%m%dT%H%M%S")}" ]
    else
      [ "DTSTART;VALUE=DATE:#{date.strftime("%Y%m%d")}",
        "DTEND;VALUE=DATE:#{(date + 1).strftime("%Y%m%d")}" ]
    end
  end

  def ics_tee_time(round)
    return nil if round.tee_time.blank?

    Time.zone.parse("#{round.plays_on} #{round.tee_time}")
  rescue ArgumentError
    nil
  end

  def ics_stamp
    @ics_stamp ||= Time.current.utc.strftime("%Y%m%dT%H%M%SZ")
  end

  def ics_escape(text)
    text.to_s.gsub(/([\\,;])/) { "\\#{Regexp.last_match(1)}" }.gsub("\n") { "\\n" }
  end

  # The cost_adjustment bounds, widened for manual trips whose whole cost rides on it.
  def max_cost_adjustment
    trip&.manual? ? MAX_MANUAL_COST : MAX_COST_ADJUSTMENT
  end

  def min_cost_adjustment
    -max_cost_adjustment
  end

  # KPC model: cost is derived from the golfer's night/round itinerary (first night comped on a
  # full-trip stay, manual adjustments preserved). Owners and admins ride free here and settle
  # their equal share through the committee settlement instead.
  def reprice_kpc
    if golfer.admin_or_owner?
      self.cost = 0
      self.reserved_all_week = true
    else
      self.cost = golfer.trip_net_total_cost(trip_id) + cost_adjustment
      self.reserved_all_week = is_full_trip
      self.deposit_policy_acknowledged_at ||= Time.current if trip.deposit_due_date.present?
    end
  end

  # Even-split model: everyone, committee included, owes the same share of the trip (no one
  # rides free). The share comes from the trip's budget or live expenses divided by the current
  # headcount, so a golfer joining or leaving changes everyone's cost; Trip#reprice_all! reprices
  # the whole roster on those changes. Manual adjustments still ride on top of the share.
  def reprice_even_split
    self.cost = trip.even_split_share + cost_adjustment
    self.reserved_all_week = golfer.admin_or_owner? || is_full_trip
    if trip.deposits_enabled? && trip.deposit_due_date.present? && !golfer.admin_or_owner?
      self.deposit_policy_acknowledged_at ||= Time.current
    end
  end

  # Manual model: itinerary is still tracked for logistics, but cost isn't derived from it. Each
  # golfer starts at 0 and the owner sets the number by hand via adjust_cost, which stores it in
  # cost_adjustment; so repricing on an itinerary edit just preserves that hand-set figure.
  def reprice_manual
    self.cost = cost_adjustment
    self.reserved_all_week = golfer.admin_or_owner? || is_full_trip
  end

  # Per-night, not per-golfer: non-overlapping golfers can share a capacity-1 bed, so
  # the bed is only over capacity when the peak of any single night exceeds it.
  def bed_capacity_not_exceeded
    others = GolferTrip.where(bed_id: bed_id).where.not(id: id).to_a
    errors.add(:bed, "is already at capacity") if GolferTrip.peak_night_load(others + [ self ]) > bed.capacity
  end

  def bed_belongs_to_same_trip
    errors.add(:bed, "belongs to a different trip") unless bed.trip.id == trip_id
  end
end
