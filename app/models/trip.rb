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
  has_many :expenses, dependent: :destroy
  has_many :bed_alert_opt_outs, dependent: :destroy
  has_many :trip_photos, dependent: :destroy
  has_one :trip_financial_summary, dependent: :destroy

  belongs_to :captain_a, class_name: "Golfer", optional: true
  belongs_to :captain_b, class_name: "Golfer", optional: true

  # The treasurer who collected this trip's golfer revenue. Optional: it falls back to the
  # club treasurer, so a club that keeps the same treasurer never sets it, while one whose
  # treasurer rotates per year sets it per trip without rewriting past trips' settlements.
  belongs_to :treasurer, class_name: "Golfer", optional: true

  validates :name, presence: true
  validate :treasurer_is_a_club_admin
  # A non-even_split trip never carries a basis or budget (guards stale data if the format
  # is switched before anyone registers).
  before_validation -> { self.even_split_basis = nil; self.budget = nil }, unless: :even_split?

  # Cost model, hand-selected by the owner at trip creation (no default, so the choice is
  # always deliberate; the trip form enforces picking one). kpc = committee-funded (default
  # golfers pay nights/rounds, committee settles the rest), even_split = everyone owes an
  # equal share, manual = owner sets each golfer's cost by hand. See /the-kpc-model.
  enum :planning_format, { kpc: "kpc", even_split: "even_split", manual: "manual" }

  # even_split only: budget = share from a target total set up front (stable for deposits),
  # live = share from actual logged expenses / headcount (fluctuates, so deposits are off).
  enum :even_split_basis, { budget: "budget", live: "live" }, prefix: :basis

  # even_split only: each participant's equal share of the trip, rounded up to the cent so the
  # collected shares never fall short of the target. The budget basis divides a target total set
  # up front; the live basis divides the actual logged expenses. Zero until a basis/budget is set
  # or anyone has registered. GolferTrip#reprice_even_split reads this, and because it depends on
  # the headcount, Trip#reprice_all! reprices the whole roster whenever a golfer joins or leaves
  # (or the budget changes).
  def even_split_share
    headcount = golfer_trips.count
    return 0 if headcount.zero?

    total = basis_live? ? total_expenses : budget.to_d
    (total / headcount).ceil(2)
  end

  # Reprice every golfer on the roster through the single pricing seam. Only even_split needs
  # it (its share depends on the headcount and budget, so one change ripples to everyone); for
  # the per-golfer formats it's a harmless no-op worth skipping. Call inside the transaction
  # that changes the roster or budget.
  def reprice_all!
    golfer_trips.includes(:golfer, :payments).each(&:reprice!)
  end

  # True for the committee-funded KPC model, including a trip with no format chosen yet (only
  # test/not-yet-configured trips), which is treated as KPC to match the pricing seam's kpc
  # fallback. Drives the KPC-only UI (man-nights, committee framing, deposit tiers, ride-free).
  def kpc_model?
    kpc? || planning_format.nil?
  end

  # Whether the cost model is fully specified, for the owner setup checklist. Every format is
  # chosen at creation, but an even_split trip also needs a basis, and a budget-basis trip a
  # budget, before its share can be computed; the per-golfer formats are set once on create.
  def cost_format_configured?
    return true unless even_split?
    return false if even_split_basis.blank?
    return true if basis_live?

    budget.to_d.positive?
  end

  # Deposits (a 50% up-front commitment) only make sense when the per-golfer cost is known at
  # registration: KPC trips and even_split trips on the budget basis. An even_split live-basis
  # trip's cost floats with actual expenses, and a manual trip's cost is hand-set after signup,
  # so deposits are suppressed for both (no ack at signup, no reminders, no deposit UI).
  def deposits_enabled?
    kpc_model? || (even_split? && basis_budget?)
  end

  # Premium features gated behind an unlock (Phase 4 billing). Expenses/settlement is
  # intentionally NOT here; it's free. "payments" gates in-app card payments (Connect).
  # Most are per-trip; "history" is club-level (see ClubUnlock) so it's bought once and
  # covers every trip. FEATURES is the full set the upsell and bundle work over.
  PER_TRIP_FEATURES = %w[beds tournament email_automation payments].freeze
  FEATURES = (PER_TRIP_FEATURES + ClubUnlock::FEATURES).freeze

  def self.monetization_enabled?
    ENV["MONETIZATION_ENABLED"] == "true"
  end

  # The gating seam. While monetization is off, everything is unlocked (free) so adoption
  # isn't blocked; when it's on, a per-trip feature needs a TripUnlock row for this trip,
  # and a club-level feature (history) defers to the club's one-time unlock.
  def unlocked?(feature)
    return true unless self.class.monetization_enabled?

    feature = feature.to_s
    return club.unlocked?(feature) if ClubUnlock::FEATURES.include?(feature)

    trip_unlocks.exists?(feature: feature)
  end

  # Marks this trip active so it shows as a live hub on the dashboard. A club can run
  # several trips at once, so activating one does not deactivate the others.
  def activate!
    update!(active: true)
  end

  def first_night
    nights.order(:stay_on).first
  end

  # Registration is open once there's an itinerary to sign up for; no manual toggle.
  def registration_open?
    nights.exists? || rounds.exists?
  end

  # The owner can only open a trip for registration once it has both a round and a night to
  # sign up for, so no one registers for a half-built itinerary. Gates the activate action.
  def openable?
    rounds.exists? && nights.exists?
  end

  # The trip's last day: the latest night or round on the calendar.
  def ends_on
    [ nights.maximum(:stay_on), rounds.maximum(:plays_on) ].compact.max
  end

  # The first calendar day golfers are on the trip: the trip's own start date, or the
  # earliest night/round if it isn't set.
  def start_date
    [ starts_on, nights.minimum(:stay_on), rounds.minimum(:plays_on) ].compact.min
  end

  # Whether the trip's first day has arrived. Trip photos only surface from this point on.
  def started?
    start_date.present? && Date.current >= start_date
  end

  # The last calendar day for display: checkout is the morning after the last night,
  # unless a later round (with no night that day) runs past it.
  def checkout_date
    last_night = nights.maximum(:stay_on)
    [ (last_night + 1 if last_night), rounds.maximum(:plays_on) ].compact.max
  end

  # Whether the trip is over (its last round or night has passed). Finalizing the books and
  # the committee settlement are both gated on this.
  def ended?
    ends_on.present? && Date.current >= ends_on
  end

  # Expenses can be finalized once the trip is over and hasn't been finalized or completed yet.
  def finalizable?
    ended? && !settled? && !completed?
  end

  # A trip can only be marked complete after its expenses are finalized (settlement gates
  # completion), which in turn can only happen once the trip is over.
  def completable?
    ended? && settled? && !completed?
  end

  # Mark complete and refresh the financial snapshot for the history page. The trip must
  # already be finalized (settled); completion is the final step after the committee settles.
  def complete!
    transaction do
      update!(completed: true)
      capture_financial_summary!
    end
  end

  # Finalize the books: lock payments and expenses and freeze the snapshot. This is what
  # reveals the committee settlement, so it comes before completion.
  def settle!
    transaction do
      update!(settled: true)
      capture_financial_summary!
    end
  end

  # Reopen the books for editing (hides the settlement again until re-finalized).
  def unsettle!
    update!(settled: false)
  end

  # Finances (payments, expenses) can only be edited while the trip isn't finalized.
  def editable?
    !settled?
  end

  # Freeze the current financial picture into a TripFinancialSummary (idempotent).
  def capture_financial_summary!
    summary = trip_financial_summary || build_trip_financial_summary
    summary.update!(
      total_revenue: total_projected_revenue,
      total_expenses: total_expenses,
      net: total_projected_revenue - total_expenses,
      committee_count: club.committee.count,
      man_nights: total_man_nights,
      registered_count: registered_default_golfer_count,
      attendee_count: golfers.distinct.count
    )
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

  # Signed free spots per night: negative means the night is oversubscribed. A golfer marked
  # reserved_all_week holds a spot every night; everyone else only on the nights they attend.
  # Nights can go over capacity because owners/admins are exempt from the full-night block, so
  # the admin bed views surface the shortfall instead of masking it.
  def bed_balance_by_night
    total          = total_bed_spots
    reserved       = golfer_trips.where(reserved_all_week: true)
    reserved_count = reserved.count
    counts = GolferNight.where(night_id: nights.select(:id))
                        .where.not(golfer_id: reserved.select(:golfer_id))
                        .group(:night_id).count
    nights.order(:stay_on).map { |night| [ night, total - reserved_count - counts.fetch(night.id, 0) ] }
  end

  # Free spots per night, floored at 0 (an oversubscribed night reads as full). Drives
  # full_night_ids and the signup/availability logic.
  def open_bed_spots_by_night
    bed_balance_by_night.map { |night, balance| [ night, [ balance, 0 ].max ] }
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

  # Golfers playing a round on a full night they have no bed for, so they're arranging
  # their own lodging. Returns [[golfer_trip, [dates]], ...] sorted by golfer name.
  def self_lodging_golfer_trips
    full_dates = nights.where(id: full_night_ids).pluck(:stay_on)
    return [] if full_dates.empty?

    golfer_trips.includes(golfer: :account).filter_map do |golfer_trip|
      dates = golfer_trip.self_lodging_dates(full_dates)
      [ golfer_trip, dates ] if dates.any?
    end.sort_by { |golfer_trip, _dates| golfer_trip.golfer.display_name.downcase }
  end

  # Default golfers in this club who haven't registered for this trip and haven't
  # opted out of bed-availability emails. Committee (owner/admin) never gets these.
  def bed_alert_recipients
    club.golfers.where(role: :default)
        .where.not(id: golfer_trips.select(:golfer_id))
        .where.not(id: bed_alert_opt_outs.select(:golfer_id))
  end

  # Whether the weekly bed-availability blast should run for this trip right now.
  # No-op once it's completed, started, has no itinerary (nobody can register), has
  # no beds entered, or is completely full.
  def bed_availability_emailable?
    return false if completed?
    return false if starts_on.present? && starts_on <= Date.current
    # Bed priority locks at the deposit deadline, so stop nudging unregistered golfers past it.
    return false if deposit_due_date.present? && Date.current > deposit_due_date
    return false unless registration_open?
    return false if total_bed_spots.zero?

    open_bed_spots_any_night.positive?
  end

  # Called after a signup. When it takes the trip from open full-week beds to none,
  # the committee is emailed. (Golfers get the weekly bed-availability blast instead.)
  def send_bed_alerts(had_open_spots)
    return unless unlocked?("email_automation")
    return if total_bed_spots.zero?

    if had_open_spots && open_bed_spots.zero?
      BulkMailJob.perform_later("bed_capacity_reached", club.committee.ids, self)
    end
  end

  # --- Automated reminder fan-out (driven by emails.rake, scoped to this trip) ---
  # Every automated send is gated by the trip's email_automation unlock, so the rake tasks
  # honor the paywall per trip. While monetization is off, unlocked? is always true and the
  # dispatch runs exactly as before. (The manual club broadcast stays free; it's club-level.)

  # One month out: a friendly "see you soon" to golfers who are paid in full. Unpaid golfers
  # are chased by the balance-reminder cadence instead (dispatch_balance_reminders). No-op otherwise.
  def dispatch_trip_reminders(today: Date.current)
    return unless unlocked?("email_automation")
    return unless starts_on
    return unless today == starts_on - 1.month

    paid_ids = golfer_trips.where(balance: 0).pluck(:golfer_id)
    BulkMailJob.perform_later("trip_reminder_paid", paid_ids, self) if paid_ids.any?
  end

  # The unpaid-balance cadence, keyed to the trip's final payment due date. Two gentle nudges
  # anchored to the trip (2 months and 45 days out), then three tied to the due date (7 days
  # before, 1 day before, and the day itself). The trip-anchored nudges are suppressed if they
  # would land on or after the due date, so an early due date can't fire them past the deadline.
  # Recipients are everyone who still owes; paying drops a golfer off the next send. No-op
  # without a due date, or on any off-schedule day.
  def dispatch_balance_reminders(today: Date.current)
    return unless unlocked?("email_automation")
    return unless balance_due_date

    stage = balance_reminder_stage(today)
    return unless stage

    ids = golfer_trips.where("balance > 0").pluck(:golfer_id)
    BulkMailJob.perform_later("balance_reminder", ids, self, stage) if ids.any?
  end

  def balance_reminder_stage(today)
    if starts_on
      return 1 if today == starts_on - 2.months && starts_on - 2.months < balance_due_date
      return 2 if today == starts_on - 45.days && starts_on - 45.days < balance_due_date
    end
    return 3 if today == balance_due_date - 7.days
    return 4 if today == balance_due_date - 1.day
    return 5 if today == balance_due_date

    nil
  end

  # A reminder lead still used by tests to place a deposit due date comfortably in the future.
  def self.deposit_reminder_lead_days
    ENV.fetch("DEPOSIT_REMINDER_LEAD_DAYS", 7).to_i
  end

  # Days before the deposit due date to send each staged reminder, keyed lead => stage. For a
  # Jan 1 deadline these land on Dec 15 (stage 1), Dec 22 (stage 2), and Dec 31 (stage 3); the
  # final call fires on the deadline itself. The staged copy is holiday-themed (see
  # GolferMailer::DEPOSIT_REMINDER_STAGES).
  def deposit_reminder_schedule
    { 17 => 1, 10 => 2, 1 => 3 }
  end

  def dispatch_deposit_reminders(today: Date.current)
    return unless unlocked?("email_automation")
    return unless deposits_enabled?
    return unless deposit_due_date

    days_until = (deposit_due_date - today).to_i
    if (stage = deposit_reminder_schedule[days_until])
      enqueue_deposit_mail("deposit_reminder", stage)
    elsif today == deposit_due_date
      enqueue_deposit_mail("deposit_final_call")
    end
  end

  # Fan a deposit mail out to the default golfers who still haven't met their 50% deposit.
  def enqueue_deposit_mail(mailer_method, *args)
    ids = default_golfer_trips.includes(:payments).reject(&:deposit_met?).map(&:golfer_id)
    BulkMailJob.perform_later(mailer_method, ids, self, *args) if ids.any?
  end

  # The weekly bed-availability blast to unregistered golfers plus a count report to the
  # committee. No-ops entirely once the trip is completed, started, closed, bedless, or full.
  def dispatch_bed_availability
    return unless unlocked?("email_automation")
    return unless bed_availability_emailable?

    recipient_ids = bed_alert_recipients.ids
    BulkMailJob.perform_later("bed_availability", recipient_ids, self) if recipient_ids.any?

    committee_ids = club.committee.ids
    BulkMailJob.perform_later("bed_count_report", committee_ids, self) if committee_ids.any?
  end

  # --- Finance & attendance stats (ported from ~/kpc) ---
  # Committee golfers (owner/admin) ride free, so revenue/deposit/man-night figures
  # count only default golfers.

  def default_golfer_trips
    golfer_trips.joins(:golfer).where(golfers: { role: Golfer.roles[:default] })
  end

  def registered_default_golfer_count
    default_golfer_trips.count
  end

  # Whole-trip default golfers whose cost the first-night-free incentive affects. The
  # toggle only applies to new signups, so flipping it with any of these on the books
  # warrants a heads-up that their costs won't recompute.
  def full_trip_default_bookings?
    default_golfer_trips.where(is_full_trip: true).exists?
  end

  def total_projected_revenue
    golfer_trips.sum(:cost)
  end

  def total_collected_revenue
    Payment.where(golfer_trip_id: golfer_trips.select(:id)).sum(:amount)
  end

  def total_outstanding
    golfer_trips.sum(:balance)
  end

  def projected_deposit_total
    default_golfer_trips.includes(:payments).sum(&:deposit_amount)
  end

  # Per golfer, anything paid beyond the deposit doesn't count, and returns can't
  # push a golfer below zero.
  def collected_deposit_total
    default_golfer_trips.includes(:payments).sum { |gt| gt.total_paid.clamp(0, gt.deposit_amount) }
  end

  # Default golfers' nights, less the comped first night on each full-trip registration
  # (only when the first-night-free incentive is on for this trip).
  def total_man_nights
    regular = { golfers: { role: Golfer.roles[:default] } }
    regular_nights = GolferNight.joins(:golfer).where(night_id: nights.select(:id)).where(regular).count
    comped = first_night_free? ? default_golfer_trips.where(is_full_trip: true).count : 0
    regular_nights - comped
  end

  def total_expenses
    expenses.sum(:amount)
  end

  # Estimated Stripe fees on the card payments collected for this trip (2.9% + $0.30 each).
  # The club absorbs these; shown on finances so the books reconcile to the actual payout.
  def card_fee_estimate
    card = Payment.by_card.where(golfer_trip_id: golfer_trips.select(:id))
    (card.sum(:amount) * BigDecimal("0.029") + card.count * BigDecimal("0.30")).round(2)
  end

  # Keep the single auto "Card processing fees" expense in step with the fees the club has
  # absorbed, attributed to the treasurer (or owner), so it rides into the committee settlement
  # like any other cost. Called whenever a card payment lands.
  def sync_card_fee_expense!
    fee = card_fee_estimate
    expense = expenses.find_or_initialize_by(stripe_fee: true)
    if fee.positive?
      payer = club.treasurer || club.owner
      return unless payer

      expense.update!(golfer: payer, description: "Card processing fees", amount: fee)
    elsif expense.persisted?
      expense.destroy!
    end
  end

  # The treasurer credited with collecting this trip's golfer revenue in the committee
  # settlement: the trip's own treasurer if set, otherwise the club default.
  def settlement_treasurer
    treasurer || club.treasurer
  end

  # What the committee is out of pocket after golfer revenue: positive = a shortfall the
  # committee covers, negative = a surplus they share back.
  def admin_net_deficit
    total_expenses - total_projected_revenue
  end

  # Each committee member's fair share of the net cost, what they actually paid (the
  # treasurer's figure offset by the golfer revenue they collected), and their balance.
  def admin_cost_breakdown
    treasurer = settlement_treasurer
    members = club.committee.includes(:account).to_a
      .sort_by { |g| [ g.id == treasurer&.id ? 0 : 1, g.display_name.to_s.downcase ] }
    return [] if members.empty?

    share = admin_net_deficit / members.size

    members.map do |golfer|
      paid = expenses.where(golfer_id: golfer.id).sum(:amount)
      is_treasurer = treasurer.present? && golfer.id == treasurer.id
      adjusted = is_treasurer ? paid - total_projected_revenue : paid
      entry = { golfer: golfer, paid: adjusted, fair_share: share, balance: adjusted - share, is_treasurer: is_treasurer }
      if is_treasurer
        entry[:expenses_paid] = paid
        entry[:revenue_collected] = total_projected_revenue
      end
      entry
    end
  end

  # Greedy creditor/debtor matching: who pays whom to settle the committee up.
  def admin_settlements
    greedy_settlement(admin_cost_breakdown)
  end

  # even_split club-wide settlement: everyone on the roster (committee included) owes an equal
  # share of the actual logged expenses, and is credited for any expense they fronted. Unlike
  # the KPC committee settlement there's no treasurer revenue offset and no ride-free; the
  # payment ledger (deposits/shares collected at registration) is deliberately out of it, so
  # this squares up the money people laid out, not the pot. Returns {golfer:, paid:,
  # fair_share:, balance:} per member, sorted by name.
  def even_split_breakdown
    members = golfer_trips.includes(golfer: :account).map(&:golfer)
                          .sort_by { |g| g.display_name.to_s.downcase }
    return [] if members.empty?

    share = total_expenses / members.size
    fronted = expenses.group(:golfer_id).sum(:amount)

    members.map do |golfer|
      paid = fronted[golfer.id] || 0
      { golfer: golfer, paid: paid, fair_share: share, balance: paid - share }
    end
  end

  # Greedy creditor/debtor matching for the even_split settlement: who pays whom to square up.
  def even_split_settlement
    greedy_settlement(even_split_breakdown)
  end

  # Per-night attendance: who's in the house and who's playing that day's round.
  def attendance_calendar
    nights.order(:stay_on).map do |night|
      round = rounds.find { |r| r.plays_on == night.stay_on }
      {
        date: night.stay_on,
        house_list: night.golfer_nights.includes(:golfer).map { |gn| gn.golfer.display_name }.sort,
        round_list: round ? round.golfer_rounds.includes(:golfer).map { |gr| gr.golfer.display_name }.sort : nil
      }
    end
  end

  private

  # Greedy creditor/debtor matching over a breakdown of {golfer:, balance:} entries: pair the
  # biggest creditor with the biggest debtor until everyone nets out. Shared by the committee
  # (kpc) and club-wide (even_split) settlements; both round to the cent.
  def greedy_settlement(breakdown)
    creditors = breakdown.map { |b| { golfer: b[:golfer], amount: b[:balance].round(2) } }
                         .select { |b| b[:amount].positive? }.sort_by { |b| -b[:amount] }
    debtors   = breakdown.map { |b| { golfer: b[:golfer], amount: (-b[:balance]).round(2) } }
                         .select { |b| b[:amount].positive? }.sort_by { |b| -b[:amount] }

    settlements = []
    ci = di = 0
    while ci < creditors.length && di < debtors.length
      amount = [ creditors[ci][:amount], debtors[di][:amount] ].min
      settlements << { payer: debtors[di][:golfer], payee: creditors[ci][:golfer], amount: amount }
      creditors[ci][:amount] -= amount
      debtors[di][:amount]   -= amount
      ci += 1 if creditors[ci][:amount] <= 0
      di += 1 if debtors[di][:amount] <= 0
    end
    settlements
  end

  # The per-trip treasurer must be an admin or owner of this trip's club (guards a forged id).
  def treasurer_is_a_club_admin
    return if treasurer.nil?

    unless treasurer.club_id == club_id && treasurer.admin_or_owner?
      errors.add(:treasurer, "must be an admin of this club")
    end
  end
end
