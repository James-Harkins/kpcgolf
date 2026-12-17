# Comprehensive Sopranos demo + test seed. Deterministic (srand), re-runnable. Dev does a full
# hard reset; PROD is safe (scoped teardown removes only demo data, see SCOPED_WIPE below).
# Run: RBENV_VERSION=3.4.10 rbenv exec ruby bin/rails runner db/seeds/sopranos.rb
#
# ============================================================================
# LOGIN ACCOUNTS (dev password for every account: "longenoughpass1"; PROD uses a random one)
# ----------------------------------------------------------------------------
#   North Jersey (DiMeo)  boss/owner ... tony@dimeo.test        (PLATFORM admin -> /platform in DEV only)
#     admins ............. silvio@dimeo.test (treasurer), paulie@dimeo.test, christopher@dimeo.test
#     18 soldiers ........ bobby@, ralph@, furio@ ... (role default) @dimeo.test
#   New York (Lupertazzi) boss/owner ... carmine@lupertazzi.test
#     admins ............. johnny@lupertazzi.test (treasurer), phil@lupertazzi.test
#   Junior's Crew (empty) boss/owner ... junior@junior.test
#   Cross-club account ... hesh@dimeo.test  (a Golfer in BOTH North Jersey and New York;
#                          logging in lands on the /clubs picker to exercise the switcher)
#
# ============================================================================
# WHAT THIS DATA LETS YOU TEST (walk these paths)
# ----------------------------------------------------------------------------
#   Auth/funnel/switcher: sign in; cross-club account -> /clubs picker + header "My clubs".
#   Dashboards: owner (Tony), admin (Paulie), default (Bobby), empty-state (Junior).
#   Trips: draft (Trip Show page), active (multi-active hubs), completed+settled (Previous Trips).
#   Registration: open trips; full-night rejection + disabled nights on the beds-work trip.
#   Finances: Paid/Unpaid/Expenses tabs, balance color, delete-reservation, committee settlement.
#   Attendance: per-night house/round calendar + open-bed grid.
#   Beds: ASSIGNED (showcase/NY) + week grid + tiers; UNASSIGNED + autofill + a FULL night (beds-work).
#   Tournament: generate/redraw/captains/scores/matchup results/scoreboard.
#   Roster: role badges; owner Members (promote/demote/transfer); Settings + Stripe connect state.
#   Paywall (export MONETIZATION_ENABLED=true): locked hub chips + per-feature upsell for all 5
#     features; history teaser vs reveal on completed trips; comped AND purchased unlocks;
#     North Jersey showcase leaves email_automation LOCKED to show the upsell.
#   Stripe: North Jersey is placeholder-connected (fake acct id) so the showcase trip shows the
#     Pay-by-card button + the auto "Card processing fees" expense; New York is NOT connected.
#   Email: club broadcast; and the rake reminders below (Letter Opener in dev).
#   Platform (tony@dimeo.test): overview counts, clubs table, club drill-down, concierge, CSV.
#
#   Reminder-aligned dates live on the North Jersey "Lake George" beds-work trip (email_automation
#   comped so the rake fires in both monetization states):
#     starts_on = today + 1 month   -> emails:send_reminders fires trip_reminder_paid/unpaid
#     deposit_due_date = today + 1 week -> emails:send_reminders fires deposit_reminder
#     open bed nights + unregistered soldiers -> emails:send_bed_availability fires
#   To test the week-out variants, nudge starts_on to today+1.week (balance_final_notice) or
#   deposit_due_date to today (deposit_final_call), then re-run the rake task.
#
# ============================================================================
# VIRGINIA BEACH 2026 CENTERPIECE (North Jersey "Virginia Beach 2026", the demo tour's star trip)
# ----------------------------------------------------------------------------
#   A completed + settled Virginia Beach trip that reproduces the real KPC XXVI books to the
#   dollar, with every feature populated (beds, deposits, tournament, careers, photos). Unlike a
#   forced-cost parity trip, each golfer's cost DERIVES from a real night/round selection, so the
#   finances reconcile if a visitor checks the math. Lives on Previous Trips (history comped so it
#   shows under monetization).
#     7 nights @ $120 (first night free) from 4/18/2026; 6 rounds 4/19-4/24 on the five real
#     courses, the two openers a la carte ($0 on the bill), the last four $75, last three tournament.
#     Projected revenue $13,460 (18 soldiers)   Total expenses $15,573   Deficit $2,113
#     fair_share = 2113 / 4 = $528.25
#   Expected settle-up (everyone reimburses the treasurer):
#     Tony (owner)        owes $468.25  ->  pays Silvio
#     Christopher (admin) owes $328.25  ->  pays Silvio
#     Paulie (admin)      owes $203.25  ->  pays Silvio
#     Silvio (treasurer)  is owed $999.75 (sole creditor; fronted the house + dinners)
# ============================================================================

srand(1821)

# PRODUCTION-SAFE. The demo is entirely reserved-domain (.test) data, which is invisible to the
# platform operator views and undeliverable by mail (see ReservedDomain), so it is safe to seed in
# prod. The ONLY prod risk is the teardown, so in prod (or a forced scoped rehearsal) we remove
# ONLY demo data and never touch a real club or account. Set DEMO_RESEED_SCOPED=1 to exercise the
# scoped path against a copy of prod in a non-prod env.
SCOPED_WIPE = Rails.env.production? || ENV["DEMO_RESEED_SCOPED"] == "1"

# In prod the demo accounts get an unguessable password: /demo auto-signs-in the owner without
# one, and these emails + this file are public, so a fixed password would let anyone log into the
# demo clubs and vandalize them. Dev keeps the known password for signing in as any character.
PASSWORD = (Rails.env.production? ? SecureRandom.base58(24) : "longenoughpass1").freeze

# delete_all (not destroy_all) skips model callbacks, notably Golfer's last-owner guard, which
# otherwise :aborts a cascading destroy of a club's sole owner. Child to parent so every foreign
# key stays satisfied.
def wipe_everything!
  [ Payment, GolferNight, GolferRound, TournamentAssignment, TournamentMatchupResult, Expense,
    BedAlertOptOut, TripUnlock, ClubUnlock, TripPhoto, GolferTrip, Bed, Bedroom, House, Night, Round,
    TripFinancialSummary, Trip, Course, Golfer, Club, ConciergeInquiry, Account ].each(&:delete_all)
end

# Remove ONLY demo data: clubs whose OWNER is on a reserved .test-style domain (positively
# selected, so an edge-case ownerless real club is never swept up), the golfers/trips under them,
# reserved-domain accounts, and reserved-domain concierge leads. Real clubs and accounts are
# untouched. Photos are destroyed (not delete_all'd) first so their blobs leave the storage volume.
def wipe_demo_only!
  demo_club_ids    = Golfer.owner.joins(:account).merge(Account.test_data).distinct.pluck(:club_id)
  demo_acct_ids    = Account.test_data.pluck(:id)
  demo_golfer_ids  = Golfer.where(club_id: demo_club_ids).or(Golfer.where(account_id: demo_acct_ids)).pluck(:id)
  demo_trip_ids    = Trip.where(club_id: demo_club_ids).pluck(:id)
  demo_gt_ids      = GolferTrip.where(trip_id: demo_trip_ids).pluck(:id)
  demo_round_ids   = Round.where(trip_id: demo_trip_ids).pluck(:id)
  demo_night_ids   = Night.where(trip_id: demo_trip_ids).pluck(:id)
  demo_house_ids   = House.where(trip_id: demo_trip_ids).pluck(:id)
  demo_bedroom_ids = Bedroom.where(house_id: demo_house_ids).pluck(:id)
  demo_bed_ids     = Bed.where(bedroom_id: demo_bedroom_ids).pluck(:id)

  TripPhoto.where(trip_id: demo_trip_ids).find_each(&:destroy) # purge Active Storage blobs/files
  Payment.where(golfer_trip_id: demo_gt_ids).delete_all
  GolferNight.where(golfer_id: demo_golfer_ids).delete_all
  GolferRound.where(golfer_id: demo_golfer_ids).delete_all
  TournamentAssignment.where(trip_id: demo_trip_ids).delete_all
  TournamentMatchupResult.where(round_id: demo_round_ids).delete_all
  Expense.where(trip_id: demo_trip_ids).delete_all
  BedAlertOptOut.where(trip_id: demo_trip_ids).delete_all
  TripUnlock.where(trip_id: demo_trip_ids).delete_all
  ClubUnlock.where(club_id: demo_club_ids).delete_all
  TripFinancialSummary.where(trip_id: demo_trip_ids).delete_all
  GolferTrip.where(id: demo_gt_ids).delete_all
  Bed.where(id: demo_bed_ids).delete_all
  Bedroom.where(id: demo_bedroom_ids).delete_all
  House.where(id: demo_house_ids).delete_all
  Night.where(id: demo_night_ids).delete_all
  Round.where(id: demo_round_ids).delete_all
  Trip.where(id: demo_trip_ids).delete_all
  Course.where(club_id: demo_club_ids).delete_all
  Golfer.where(id: demo_golfer_ids).delete_all
  Club.where(id: demo_club_ids).delete_all
  ConciergeInquiry.where("email ~* ?", ReservedDomain::SQL_PATTERN).delete_all
  Account.where(id: demo_acct_ids).delete_all
end

if SCOPED_WIPE
  puts "Reseeding demo data only (real clubs and accounts untouched)..."
  wipe_demo_only!
else
  puts "Wiping existing data..."
  wipe_everything!
end

# --- Golfer / membership helpers ---

def make_account(full, local, domain)
  first, last = full.split(/\s+/, 2)
  Account.create!(first_name: first, last_name: last, email: "#{local}@#{domain}", password: PASSWORD)
end

def make_golfer(club, full, nick, local, domain, role)
  add_membership(make_account(full, local, domain), club, role, nick)
end

# Reuse an existing account in a second club (drives the club switcher).
def add_membership(account, club, role, nickname)
  Golfer.create!(account: account, club: club, nickname: nickname, role: role)
end

def connect_stripe(club)
  # The demo id is a placeholder: it makes the Pay-by-card button appear but cannot
  # actually charge (Stripe rejects the key for an account it doesn't own, which the
  # controller now handles gracefully). To exercise a real direct charge end to end,
  # set STRIPE_TEST_CONNECT_ACCOUNT to a chargeable test Connect account id.
  account_id = ENV.fetch("STRIPE_TEST_CONNECT_ACCOUNT", "acct_demo_#{club.slug}")
  club.update!(stripe_account_id: account_id, stripe_charges_enabled: true)
end

# --- Itinerary / house / bed helpers ---

def add_itinerary(trip, start, course_names, night_cost, round_cost, a_la_carte: 0)
  region = trip.name.sub(/\s+\d{4}\z/, "")
  courses = course_names.map { |name| trip.club.courses.find_or_create_by!(name: name) { |c| c.region = region } }
  nights = (0..3).map { |i| trip.nights.create!(stay_on: start + i, cost: night_cost) }
  rounds = (0..3).map do |i|
    # The first `a_la_carte` rounds are pay-at-the-course (off the trip bill); the model
    # forces their cost to 0. These are the opening, non-tournament rounds.
    trip.rounds.create!(plays_on: start + i, course: courses[i % courses.size], cost: round_cost,
                        tee_time: format("%02d:30", 8 + i), is_tournament_round: i >= 2,
                        a_la_carte: i < a_la_carte)
  end
  [ nights, rounds ]
end

# One house sized to the given headcount; ranks are unique across the trip (single house).
def build_house(trip, headcount)
  house = trip.houses.create!(name: "#{trip.name.split.first} House", address: "1 Fairway Drive", url: "https://www.airbnb.com")
  rank = 1
  master = house.bedrooms.create!(name: "Master Suite")
  master.beds.create!(description: "King, private bath", capacity: 1, rank: rank)
  rank += 1
  remaining = [ headcount - 1, 0 ].max
  (remaining / 2.0).ceil.times do |i|
    bedroom = house.bedrooms.create!(name: "Bedroom #{i + 2}")
    bedroom.beds.create!(description: "Two queens", capacity: 2, rank: rank)
    rank += 1
  end
  house
end

# A house with an exact list of bed capacities, to engineer a known spot count (beds-work trip).
def build_fixed_house(trip, capacities)
  house = trip.houses.create!(name: "#{trip.name.split.first} Lodge", address: "9 Pinehigh Road", url: "https://www.airbnb.com")
  capacities.each_with_index do |cap, i|
    bedroom = house.bedrooms.create!(name: "Bedroom #{i + 1}")
    bedroom.beds.create!(description: cap == 1 ? "Queen" : "Two queens", capacity: cap, rank: i + 1)
  end
  house
end

def assign_beds(trip)
  slots = trip.beds.order(:rank).flat_map { |bed| Array.new(bed.capacity, bed) }
  trip.bed_priority_order.each_with_index do |golfer_trip, i|
    golfer_trip.update!(bed: slots[i]) if slots[i]
  end
end

# Register a golfer for the whole trip. Committee (owner/admin) ride free and hold a bed all week;
# default golfers get the computed cost and owe it until they pay.
def register(trip, golfer, nights, rounds)
  golfer_trip = GolferTrip.create!(golfer: golfer, trip: trip, is_full_trip: true)
  nights.each { |night| golfer.golfer_nights.create!(night: night) }
  rounds.each { |round| golfer.golfer_rounds.create!(round: round) }
  if golfer.admin_or_owner?
    golfer_trip.update!(cost: 0, balance: 0, is_paid: true, reserved_all_week: true)
  else
    cost = golfer.trip_net_total_cost(trip.id)
    golfer_trip.update!(cost: cost, balance: cost)
  end
  golfer_trip
end

# --- Payment / tier helpers ---

# Spread default golfers across every payment state and bed tier, keyed off the deposit deadline.
# Tier 1 = deposit met on time, tier 2 = met late, tier 3 = partial/nothing (not met).
def seed_payment_states(trip, golfers)
  due = trip.deposit_due_date
  golfers.each_with_index do |golfer, idx|
    gt = golfer.golfer_trips.find_by(trip: trip)
    deposit = gt.deposit_amount
    case idx % 5
    when 0 then gt.payments.create!(amount: gt.cost, created_at: (due - 5).to_time)                 # paid in full (tier 1)
    when 1 then gt.payments.create!(amount: deposit, created_at: (due - 4).to_time)                 # deposit on time (tier 1)
    when 2 then gt.payments.create!(amount: deposit, created_at: (due + 7).to_time)                 # deposit late (tier 2)
    when 3 then gt.payments.create!(amount: [ deposit / 2, 1 ].max, created_at: (due - 2).to_time)  # partial, below deposit (tier 3)
    when 4 then nil                                                                                  # nothing paid (tier 3)
    end
    gt.recompute_balance!
  end
end

# A refund that drops a golfer back below their deposit, so the ledger shows a return and the
# deposit un-meets (tier 3). Picks a golfer who had met their deposit.
def seed_return(trip, golfer)
  gt = golfer.golfer_trips.find_by(trip: trip)
  gt.payments.create!(amount: -gt.deposit_amount, created_at: (trip.deposit_due_date + 10).to_time)
  gt.recompute_balance!
end

# An in-app card payment: a Payment carrying a Stripe session id, then re-sync the auto card-fee
# expense so the "Card processing fees" line and the Pay-by-card UI both demo.
def pay_by_card(golfer_trip, amount)
  golfer_trip.payments.create!(amount: amount, stripe_checkout_session_id: "cs_test_demo_#{golfer_trip.id}")
  golfer_trip.recompute_balance!
  golfer_trip.trip.sync_card_fee_expense!
end

# --- Expense / tournament helpers ---

# Realistic committee expenses, modeled on the real KPC books: expenses slightly exceed golfer
# revenue so each committee member nets a few hundred out of pocket. The treasurer fronts the
# big stuff (house, dinners).
def seed_expenses(trip, committee, revenue)
  per_admin = [ 410, 475, 520, 560 ].sample
  target = revenue + committee.size * per_admin
  treasurer = trip.club.treasurer || committee.find(&:owner?) || committee.first
  others = committee.reject { |g| g == treasurer }

  items = [
    [ "House rental", (target * 0.56).round, treasurer ],
    [ "Tuesday dinner", (target * 0.085).round, treasurer ],
    [ "Wednesday dinner", (target * 0.07).round, treasurer ],
    [ "Thursday dinner", (target * 0.075).round, treasurer ],
    [ "Friday closing dinner", (target * 0.09).round, treasurer ],
    [ "Bar tabs", (target * 0.06).round, others[0] || treasurer ],
    [ "Carts and greens fees overage", (target * 0.04).round, others[1] || others[0] || treasurer ]
  ]
  items << [ "Misc, tips, and supplies", target - items.sum { |_, amount, _| amount }, treasurer ]

  items.each do |description, amount, payer|
    trip.expenses.create!(golfer: payer, description: description, amount: amount) if amount.positive?
  end
end

# Upcoming (not-yet-happened) trips have only early money out the door: a house deposit and a
# tee-time hold fronted by the committee, not the full house + dinners of a finished trip.
def seed_early_expenses(trip, committee)
  treasurer = trip.club.treasurer || committee.find(&:owner?) || committee.first
  other = committee.find { |g| g != treasurer } || treasurer
  deposit = (trip.total_projected_revenue * 0.25).round
  trip.expenses.create!(golfer: treasurer, description: "House rental deposit", amount: deposit) if deposit.positive?
  trip.expenses.create!(golfer: other, description: "Tee-time deposits", amount: 300)
end

def run_tournament(trip, golfers, rounds)
  non_tournament = rounds.reject(&:is_tournament_round)
  golfers.each do |golfer|
    non_tournament.each { |round| golfer.golfer_rounds.find_by(round: round)&.update!(score: rand(74..101)) }
  end
  trip.update!(captain_a_id: golfers[0].id, captain_b_id: golfers[1].id,
               team_a_name: "Team #{golfers[0].display_name}", team_b_name: "Team #{golfers[1].display_name}")
  TournamentAssignment.generate_for_trip(trip)
  trip.rounds.tournament.each do |round|
    TournamentAssignment.where(trip: trip, round: round).distinct.pluck(:matchup_group).each do |group|
      round.tournament_matchup_results.create!(matchup_group: group, result: %w[A B tie A B].sample)
    end
  end
end

# --- Unlock helpers (only matter with MONETIZATION_ENABLED=true) ---

# Comped unlocks: free rows an admin granted in-app (no Stripe charge). History is club-level
# (one unlock covers every trip), so it routes to the club; the rest are per trip.
def comp_unlocks(trip, features, by)
  features.each do |feature|
    feature = feature.to_s
    target = ClubUnlock::FEATURES.include?(feature) ? trip.club.club_unlocks : trip.trip_unlocks
    target.find_or_create_by!(feature: feature) do |unlock|
      unlock.comped = true
      unlock.price_cents = 0
      unlock.purchased_at = Time.current
      unlock.purchased_by = by
    end
  end
end

# A purchased unlock: the shape the Stripe webhook writes (charged, with a session id).
def purchase_unlock(trip, feature, by:)
  feature = feature.to_s
  if ClubUnlock::FEATURES.include?(feature)
    trip.club.club_unlocks.find_or_create_by!(feature: feature) do |unlock|
      unlock.comped = false
      unlock.price_cents = ClubUnlock::PRICES.fetch(feature)
      unlock.purchased_at = Time.current
      unlock.purchased_by = by
      unlock.stripe_checkout_session_id = "cs_test_unlock_club#{trip.club_id}_#{feature}"
    end
  else
    trip.trip_unlocks.find_or_create_by!(feature: feature) do |unlock|
      unlock.comped = false
      unlock.price_cents = TripUnlock::PRICES.fetch(feature)
      unlock.purchased_at = Time.current
      unlock.purchased_by = by
      unlock.stripe_checkout_session_id = "cs_test_unlock_#{trip.id}_#{feature}"
    end
  end
end

# --- Trip builders ---

def build_completed_trip(club, name, start, course_names, golfers)
  trip = club.trips.create!(name: name, starts_on: start, deposit_due_date: start - 21)
  nights, rounds = add_itinerary(trip, start, course_names, 160, 135)
  build_house(trip, golfers.size)

  golfers.each_with_index do |golfer, idx|
    golfer_trip = register(trip, golfer, nights, rounds)
    next if golfer.admin_or_owner?

    deposit = golfer_trip.deposit_amount
    deposit_date = trip.deposit_due_date + (idx.odd? ? -6 : 5) # spread on-time vs late deposits
    golfer_trip.payments.create!(amount: deposit, created_at: deposit_date.to_time)
    golfer_trip.payments.create!(amount: golfer_trip.cost - deposit, created_at: (start - 3).to_time)
    golfer_trip.recompute_balance!
  end

  seed_expenses(trip, golfers.select(&:admin_or_owner?), trip.total_projected_revenue)
  run_tournament(trip, golfers, rounds)
  assign_beds(trip)
  trip.settle!   # finalize the books (locks + snapshot + reveals settlement)
  trip.complete! # then mark complete
  puts "  completed: #{name} (#{golfers.size} golfers, finalized + complete)"
  trip
end

# A fully-worked active trip: beds entered AND assigned, every payment state / bed tier, a return,
# and a generated tournament. The paywall/Stripe extras are layered on by the caller.
def build_active_trip(club, name, start, course_names, committee, golfers, first_night_free: true, a_la_carte_rounds: 0)
  trip = club.trips.create!(name: name, starts_on: start, deposit_due_date: Date.current - 1.week, first_night_free: first_night_free)
  nights, rounds = add_itinerary(trip, start, course_names, 175, 150, a_la_carte: a_la_carte_rounds)
  build_house(trip, committee.size + golfers.size)

  committee.each { |g| register(trip, g, nights, rounds) }
  golfers.each { |g| register(trip, g, nights, rounds) }
  seed_payment_states(trip, golfers)
  seed_return(trip, golfers[2]) if golfers.size > 2
  golfers.first&.golfer_trips&.find_by(trip: trip)&.update!(reserved_all_week: true)

  assign_beds(trip)
  run_tournament(trip, committee + golfers, rounds)
  trip.activate!
  puts "  active: #{name} (beds assigned, tournament set)"
  trip
end

# The beds-work trip: beds entered but UNASSIGNED, engineered so the first night is FULL while
# the others have room (exercises autofill, full-night signup rejection, and bed availability).
# Carries the reminder-aligned dates and comps email_automation so the rake tasks fire.
def build_beds_work_trip(club, name, course_names, registered, owner)
  trip = club.trips.create!(name: name, starts_on: Date.current + 1.month, deposit_due_date: Date.current + 1.week)
  nights, rounds = add_itinerary(trip, trip.starts_on, course_names, 170, 145)
  build_fixed_house(trip, [ 2, 2, 2, 2 ]) # 8 spots; the first night fills to capacity

  registered.each_with_index do |golfer, idx|
    full_week = idx < registered.size / 2
    attend_nights = full_week ? nights : [ nights.first ]       # everyone comes the first night
    attend_rounds = full_week ? rounds : [ rounds.first ]
    golfer_trip = GolferTrip.create!(golfer: golfer, trip: trip, is_full_trip: full_week)
    attend_nights.each { |night| golfer.golfer_nights.create!(night: night) }
    attend_rounds.each { |round| golfer.golfer_rounds.create!(round: round) }
    cost = golfer.trip_net_total_cost(trip.id)
    golfer_trip.update!(cost: cost, balance: cost)
    # Populate the ledger across states: two paid in full (trip_reminder_paid), two deposit-only
    # (met their 50%), the rest still owing with nothing down so deposit_reminder keeps firing.
    if idx < 2
      golfer_trip.mark_paid!
    elsif idx < 4
      deposit = golfer_trip.deposit_amount
      golfer_trip.payments.create!(amount: deposit) if deposit.positive?
      golfer_trip.recompute_balance!
    end
  end

  comp_unlocks(trip, %w[beds email_automation], owner) # beds reachable + reminders fire under monetization
  # beds intentionally left UNASSIGNED
  trip.activate!
  puts "  active: #{name} (beds UNASSIGNED, first night full, reminders armed)"
  trip
end

# The Virginia Beach 2026 centerpiece: a completed, fully-worked trip reproducing the real
# KPC XXVI books to the dollar, with costs DERIVED from real selections (not forced). The star of
# the public read-only demo tour.
KPC_XXVI_START = Date.new(2026, 4, 18).freeze
KPC_XXVI_COURSES = [
  "Virginia Beach National Golf Club", "Heron Ridge Golf Club", "Honey Bee Golf Club",
  "Stumpy Lake Golf Course", "Red Wing Lake Golf Course"
].freeze
KPC_XXVI_TEE_TIMES = %w[07:40 08:00 07:50 08:10 07:30 08:20].freeze

# The 18 real signups, each as [attended night day-indexes (0..6 => 4/18..4/24),
# round day-indexes played (0..5 => 4/19..4/24), cost adjustment]. Rounds 0,1 are a-la-carte
# openers ($0 on the bill); rounds 2..5 cost $75; rounds 3,4,5 are the tournament. Every cost
# derives from the selection, so revenue sums to exactly $13,460.
KPC_XXVI_SELECTIONS = [
  [ [ 0, 1, 2, 3, 4, 5, 6 ], [ 0, 1, 2, 3, 4, 5 ], 0 ], # whole trip, all rounds -> $1,020
  [ [ 0, 1, 2, 3, 4, 5, 6 ], [ 0, 1, 2, 3, 4, 5 ], 0 ], # $1,020
  [ [ 0, 1, 2, 3, 4, 5, 6 ], [ 0, 1, 2, 3, 4, 5 ], 0 ], # $1,020
  [ [ 0, 1, 2, 3, 4, 5, 6 ], [ 0, 1, 2, 3, 4, 5 ], 0 ], # $1,020
  [ [ 0, 1, 2, 3, 4, 5, 6 ], [ 0, 1, 2, 3, 4, 5 ], 0 ], # $1,020
  [ [ 0, 1, 2, 3, 4, 5, 6 ], [ 0, 1, 2, 3, 4, 5 ], 0 ], # $1,020
  [ [ 0, 1, 2, 3, 4, 5, 6 ], [ 0, 1, 2, 3, 4, 5 ], 0 ], # $1,020
  [ [ 3, 4, 5, 6 ],          [ 2, 3, 4, 5 ],       0 ], # 4 nights, 4 paid rounds -> $780
  [ [ 3, 4, 5, 6 ],          [ 2, 3, 4 ],          0 ], # 4 nights, 3 paid rounds -> $705
  [ [ 0 ],                   [],                   5 ], # 1 night, no rounds, +$5 -> $125
  [ [ 1, 2, 3, 4 ],          [ 0, 1, 2, 3 ],       0 ], # 4 nights, 2 openers + 2 paid -> $630
  [ [ 1, 2, 3, 4 ],          [ 0, 1, 2, 3 ],       0 ], # 4 nights, 2 openers + 2 paid -> $630
  [ [ 2, 3, 4 ],             [ 2, 3, 4 ],          0 ], # 3 nights, 3 paid rounds -> $585
  [ [ 2, 3, 4 ],             [ 2, 3, 4 ],          0 ], # 3 nights, 3 paid rounds -> $585
  [ [ 2, 3 ],                [ 2 ],                0 ], # 2 nights, 1 paid round -> $315
  [ [ 2, 3 ],                [ 2 ],                0 ], # 2 nights, 1 paid round -> $315
  [ [ 1, 2, 3, 4, 5 ],       [ 2, 3, 4, 5 ],       0 ], # 5 nights, 4 paid rounds -> $900
  [ [ 1, 2, 3, 4, 5 ],       [ 0, 1, 2, 3 ],       0 ]  # 5 nights, 2 openers + 2 paid -> $750
].freeze

# Two houses (main + overflow), 22 bed spots total, ranked 1..12 across the trip. Sized so the
# peak night (21 in the house) fits with a spot to spare.
def build_xxvi_houses(trip)
  main = trip.houses.create!(name: "Sandbridge Oceanfront House", address: "2 Sandfiddler Road, Virginia Beach, VA", url: "https://www.airbnb.com")
  main.bedrooms.create!(name: "Primary Suite").beds.create!(description: "King, private bath", capacity: 1, rank: 1)
  6.times { |i| main.bedrooms.create!(name: "Main Bedroom #{i + 2}").beds.create!(description: "Two queens", capacity: 2, rank: i + 2) }

  over = trip.houses.create!(name: "The Overflow Cottage", address: "6 Sandpiper Road, Virginia Beach, VA", url: "https://www.airbnb.com")
  over.bedrooms.create!(name: "Cottage Primary").beds.create!(description: "King", capacity: 1, rank: 8)
  4.times { |i| over.bedrooms.create!(name: "Cottage Bedroom #{i + 2}").beds.create!(description: "Two queens", capacity: 2, rank: i + 9) }
end

# Sopranos golf stills (dropped into public/ by James) for the trip gallery and career pages,
# attributed to golfers who are actually in each shot so the "uploaded by" line varies.
# Dev-only; attaches via Active Storage disk. Content type is sniffed, so swapping formats is fine.
def attach_trip_photo(trip, golfer, file, caption)
  path = Rails.root.join("public", file)
  return unless golfer && File.exist?(path) # graceful no-op if the still isn't on this machine

  photo = trip.trip_photos.new(golfer: golfer, caption: caption)
  photo.image.attach(io: File.open(path), filename: file, content_type: Marcel::MimeType.for(path))
  photo.save!
end

def seed_trip_photos(trip, committee, registered)
  attach_trip_photo(trip, registered[0], "tony big hitter.webp",                   "Big Tony lets one fly off the first tee")
  attach_trip_photo(trip, registered[2], "tony and furio bump into a friend.webp", "Tony and Furio run into an old friend at the turn")
  attach_trip_photo(trip, committee[1],  "tony sil mikey junior.webp",             "The crew out at Honey Bee")
end

def build_kpc_xxvi(club, owner, treasurer, admin2, admin3, soldiers)
  start = KPC_XXVI_START
  trip = club.trips.create!(name: "Virginia Beach 2026", starts_on: start, planning_format: "kpc",
                            first_night_free: true, deposit_due_date: start - 21)

  courses = KPC_XXVI_COURSES.map { |name| club.courses.find_or_create_by!(name: name) { |c| c.region = "Virginia Beach" } }
  nights = (0..6).map { |i| trip.nights.create!(stay_on: start + i, cost: 120) }
  rounds = (0..5).map do |i|
    trip.rounds.create!(plays_on: start + 1 + i, course: courses[i % courses.size],
                        cost: (i < 2 ? 0 : 75), a_la_carte: i < 2, is_tournament_round: i >= 3,
                        tee_time: KPC_XXVI_TEE_TIMES[i])
  end

  committee = [ owner, treasurer, admin2, admin3 ]
  committee.each { |g| register(trip, g, nights, rounds) } # ride free, reserved all week

  registered = soldiers.first(18)
  registered.each_with_index do |golfer, idx|
    night_ix, round_ix, adj = KPC_XXVI_SELECTIONS[idx]
    gt = GolferTrip.create!(golfer: golfer, trip: trip, is_full_trip: night_ix.size == nights.size)
    night_ix.each { |i| golfer.golfer_nights.create!(night: nights[i]) }
    round_ix.each { |i| golfer.golfer_rounds.create!(round: rounds[i]) }
    gt.reprice! # derive cost from the selection
    gt.adjust_cost(adjustment: adj, note: "Late single-night add") unless adj.zero?

    # A finished trip: most paid in full, with deposit timing varied so the bed-priority tiers
    # (met on time / met late / not met) all populate. A couple still owe.
    deposit = gt.deposit_amount
    due = trip.deposit_due_date
    dep_at = (idx.even? ? due - rand(2..10) : due + rand(2..8)).to_time
    if idx < 15
      gt.payments.create!(amount: deposit, created_at: dep_at) if deposit.positive?
      gt.payments.create!(amount: gt.cost - deposit, created_at: (start - rand(2..7)).to_time) if gt.cost > deposit
    elsif idx < 17
      gt.payments.create!(amount: deposit, created_at: dep_at) if deposit.positive? # deposit met, balance still owed
    else
      gt.payments.create!(amount: (deposit / 2).ceil(2), created_at: dep_at) if deposit.positive? # below deposit (tier 3)
    end
    gt.recompute_balance!
  end

  expenses = [
    [ owner,     "Tournament scoring and tech",     60 ],
    [ admin2,    "Opening-night bar tab",          325 ],
    [ admin3,    "Range balls and practice",       200 ],
    [ treasurer, "House rental (7 nights)",       8303 ],
    [ treasurer, "Tuesday dinner",                1027 ],
    [ treasurer, "Wednesday dinner",               723 ],
    [ treasurer, "Thursday dinner",                728 ],
    [ treasurer, "Friday closing dinner",          928 ],
    [ treasurer, "Welcome bags and shirts",       1320 ],
    [ treasurer, "Carts and greens-fee overage",  1329 ],
    [ treasurer, "Caddies and forecaddies",        630 ]
  ]
  expenses.each { |payer, description, amount| trip.expenses.create!(golfer: payer, description: description, amount: amount) }

  build_xxvi_houses(trip)
  assign_beds(trip)
  run_tournament(trip, committee + registered, rounds)
  seed_trip_photos(trip, committee, registered)

  trip.settle!
  trip.complete!
  puts "  completed: Virginia Beach 2026 (derived revenue $#{trip.total_projected_revenue}, expenses $#{trip.total_expenses}, man-nights #{trip.total_man_nights})"
  trip
end

def build_draft_trip(club, name)
  trip = club.trips.create!(name: name) # no itinerary, not activated: the draft-only Trip Show page
  puts "  draft: #{name}"
  trip
end

# ============================================================================
# North Jersey (DiMeo): the kitchen-sink club
# ============================================================================
puts "\nNorth Jersey (dimeo.test)"
north = Club.create!(name: "North Jersey")

tony        = make_golfer(north, "Tony Soprano", "Tony", "tony", "dimeo.test", :owner)
paulie      = make_golfer(north, "Peter Gualtieri", "Paulie Walnuts", "paulie", "dimeo.test", :admin)
silvio      = make_golfer(north, "Silvio Dante", "Silvio", "silvio", "dimeo.test", :admin)
christopher = make_golfer(north, "Christopher Moltisanti", "Christopher", "christopher", "dimeo.test", :admin)

north.update!(treasurer: silvio, treasurer_venmo: "@silvio-dante", treasurer_paypal: "paypal.me/silviodante")
connect_stripe(north)

NORTH_SOLDIERS = [
  [ "Bobby Baccalieri", "Bobby Bacala", "bobby" ],
  [ "Ralph Cifaretto", "Ralphie", "ralph" ],
  [ "Furio Giunta", "Furio", "furio" ],
  [ "Vito Spatafore", "Vito", "vito" ],
  [ "Richie Aprile", "Richie", "richie" ],
  [ "Eugene Pontecorvo", "Eugene", "eugene" ],
  [ "Patsy Parisi", "Patsy", "patsy" ],
  [ "Salvatore Bonpensiero", "Big Pussy", "pussy" ],
  [ "Gigi Cestone", "Gigi", "gigi" ],
  [ "Benny Fazio", "Benny", "benny" ],
  [ "Carlo Gervasi", "Carlo", "carlo" ],
  [ "Jackie Aprile Jr", "Jackie Jr", "jackiejr" ],
  [ "Paulie Germani", "Little Paulie", "littlepaulie" ],
  [ "Artie Bucco", "Artie", "artie" ],
  [ "Davey Scatino", "Davey", "davey" ],
  [ "Raymond Curto", "Ray", "ray" ],
  [ "Jimmy Altieri", "Jimmy", "jimmy" ],
  [ "Beansie Gaeta", "Beansie", "beansie" ]
].freeze

soldiers = NORTH_SOLDIERS.map { |full, nick, local| make_golfer(north, full, nick, local, "dimeo.test", :default) }

# North Jersey's only completed trip is the Virginia Beach 2026 centerpiece below (history comped,
# so it reveals under monetization). The locked-history Previous Trips teaser is demoed by
# Junior's Crew (Boca Raton 2024), which has no history unlock.

# Premium showcase active trip (Stripe + paywall centerpiece). NOT the parity trip.
showcase = build_active_trip(north, "Scottsdale 2027", Date.new(2027, 5, 10),
                             [ "TPC Scottsdale", "Troon North" ], [ tony, paulie, silvio, christopher ], soldiers.first(12),
                             a_la_carte_rounds: 2) # opening two rounds are pay-at-the-course
seed_early_expenses(showcase, [ tony, paulie, silvio, christopher ]) # early deposits only (upcoming trip)
pay_by_card(soldiers[3].golfer_trips.find_by(trip: showcase), 600) # a card payment -> auto card-fee expense + Pay-by-card UI
# Discount a golfer who is NOT paid in full (soldiers[7] = deposit only), so the discount
# doesn't leave them overpaid and the finances summary still reconciles.
soldiers[7].golfer_trips.find_by(trip: showcase).adjust_cost(adjustment: -75, note: "Goodwill, helped organize") # a discount
soldiers[6].golfer_trips.find_by(trip: showcase).adjust_cost(adjustment: 50, note: "Single-room premium")        # a surcharge
comp_unlocks(showcase, %w[beds payments], tony)                    # comped
purchase_unlock(showcase, :tournament, by: silvio)                 # purchased (charged)
# email_automation left LOCKED on purpose, so the hub lock chip + upsell show.

# Beds-work active trip: UNASSIGNED beds, a full first night, reminder-aligned dates.
lake = build_beds_work_trip(north, "Lake George 2027", [ "Lake George National", "Sagamore Golf" ], soldiers.first(8), tony)
seed_early_expenses(lake, [ tony, paulie, silvio, christopher ]) # early deposits only (upcoming trip)
BedAlertOptOut.create!(golfer: soldiers[8], trip: lake) # an unregistered soldier who opted out of bed-availability mail

# KPC XXVI centerpiece (the demo tour's star): completed + settled, every feature populated.
xxvi = build_kpc_xxvi(north, tony, silvio, paulie, christopher, soldiers)
comp_unlocks(xxvi, %w[beds tournament history email_automation], tony) # all features show under monetization

build_draft_trip(north, "Bandon Dunes 2028")

# ============================================================================
# New York (Lupertazzi): a second full club, NOT Stripe-connected
# ============================================================================
puts "\nNew York (lupertazzi.test)"
newyork = Club.create!(name: "New York")

carmine = make_golfer(newyork, "Carmine Lupertazzi", "Carmine", "carmine", "lupertazzi.test", :owner)
johnny  = make_golfer(newyork, "John Sacrimoni", "Johnny Sack", "johnny", "lupertazzi.test", :admin)
phil    = make_golfer(newyork, "Phil Leotardo", "Phil", "phil", "lupertazzi.test", :admin)
newyork.update!(treasurer: johnny, treasurer_venmo: "@johnny-sack", treasurer_paypal: "paypal.me/johnnysack")

NY_SOLDIERS = [
  [ "Carmine Lupertazzi Jr", "Little Carmine", "littlecarmine" ],
  [ "Billy Leotardo", "Billy", "billy" ],
  [ "Gerry Torciano", "Gerry", "gerry" ],
  [ "Rusty Millio", "Rusty", "rusty" ],
  [ "Angelo Garepe", "Angelo", "angelo" ],
  [ "Butch DeConcini", "Butch", "butch" ],
  [ "Faustino Santoro", "Doc", "doc" ],
  [ "Lorraine Calluzzo", "Lorraine", "lorraine" ]
].freeze

ny_soldiers = NY_SOLDIERS.map { |full, nick, local| make_golfer(newyork, full, nick, local, "lupertazzi.test", :default) }

ny_history = build_completed_trip(newyork, "Hilton Head 2024", Date.new(2024, 5, 20),
                                  [ "Harbour Town Golf Links", "Palmetto Dunes" ], [ carmine, johnny, phil ] + ny_soldiers.first(6))
comp_unlocks(ny_history, %w[tournament history], carmine) # a different unlock mix than North Jersey
attach_trip_photo(ny_history, johnny, "johnny sack tees off.jpg", "Johnny Sack tees off at Harbour Town")

# Pebble Beach ships with the first-night-free incentive OFF, so full-timers pay every night
# (contrast with North Jersey's trips, which keep it on).
ny_active = build_active_trip(newyork, "Pebble Beach 2027", Date.new(2027, 5, 17),
                              [ "Pebble Beach Golf Links", "Spyglass Hill" ], [ carmine, johnny, phil ], ny_soldiers,
                              first_night_free: false)
comp_unlocks(ny_active, %w[beds], carmine)
purchase_unlock(ny_active, :history, by: johnny)

# ============================================================================
# Junior's Crew: a small club with a draft trip and one completed trip whose history is
# left LOCKED (no history unlock anywhere in this club), so the Previous Trips page shows
# the "Trip history is locked" teaser and upsell under monetization.
# ============================================================================
puts "\nJunior's Crew (junior.test)"
juniors = Club.create!(name: "Juniors Crew")
junior_boss = make_golfer(juniors, "Corrado Soprano", "Junior", "junior", "junior.test", :owner)
make_golfer(juniors, "Mikey Palmice", "Mikey", "mikey", "junior.test", :default)

JUNIORS_SOLDIERS = [
  [ "Chucky Signore", "Chucky", "chucky" ],
  [ "Donnie Paduana", "Donnie", "donnie" ],
  [ "Philly Parisi", "Philly Spoons", "philly" ],
  [ "Larry Barese", "Larry Boy", "larry" ]
].freeze
juniors_soldiers = JUNIORS_SOLDIERS.map { |full, nick, local| make_golfer(juniors, full, nick, local, "junior.test", :default) }

build_completed_trip(juniors, "Boca Raton 2024", Date.new(2024, 5, 15),
                     [ "The Boca Raton Resort", "Broken Sound" ], [ junior_boss ] + juniors_soldiers)
# history intentionally left LOCKED for this club (no comp_unlocks/purchase_unlock history call)

build_draft_trip(juniors, "Pinehurst 2028")

# ============================================================================
# Cross-club account: Hesh is a Golfer in BOTH North Jersey and New York.
# Logging in as hesh@dimeo.test lands on the /clubs picker (switcher).
# ============================================================================
hesh = make_golfer(north, "Hesh Rabkin", "Hesh", "hesh", "dimeo.test", :default)
add_membership(hesh.account, newyork, :default, "Hesh")
puts "\nCross-club: #{hesh.email} is in North Jersey and New York"

# Johnny Sack runs New York but is also a (default) member of North Jersey.
add_membership(johnny.account, north, :default, "Johnny Sack")
puts "Cross-club: #{johnny.email} is in New York and North Jersey"

# ============================================================================
# Concierge inquiries (platform concierge list)
# ============================================================================
[
  [ "Artie Bucco", "artie@vesuvio.test", "8-10", "Looking to plan a 3-day outing for the restaurant crew next spring. What does pricing look like?" ],
  [ "Dr. Jennifer Melfi", "jennifer@melfi.test", "4", "A small group of us play every year, interested in the bed-assignment feature." ],
  [ "Hugh DeAngelis", "hugh@deangelis.test", "12", "Family reunion golf trip, need help with the kitchen pass." ]
].each { |name, email, group_size, message| ConciergeInquiry.create!(name: name, email: email, group_size: group_size, message: message) }
puts "Concierge inquiries: #{ConciergeInquiry.count}"

# ============================================================================
puts "\nDone. Clubs seeded:"
Club.find_each do |club|
  owner = club.owner
  puts "  #{club.name}  ->  /c/#{club.slug}  (boss: #{owner.display_name} / #{owner.email}, pass: #{PASSWORD})"
end
puts "Platform admin: tony@dimeo.test  ->  /platform"
