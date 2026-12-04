# Comprehensive Sopranos demo + test seed. Deterministic (srand), re-runnable, dev-only.
# Run: RBENV_VERSION=3.4.10 rbenv exec ruby bin/rails runner db/seeds/sopranos.rb
#
# ============================================================================
# LOGIN ACCOUNTS (shared password for every account: "longenoughpass1")
# ----------------------------------------------------------------------------
#   North Jersey (DiMeo)  boss/owner ... tony@dimeo.test        (also PLATFORM admin -> /platform)
#     admins ............. paulie@dimeo.test (treasurer), silvio@dimeo.test, christopher@dimeo.test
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
# KPC-2026 SETTLE-UP PARITY (North Jersey "Virginia Beach 2026" active trip)
# ----------------------------------------------------------------------------
#   This trip is finalized + completed (the Part 5 walkthrough outcome), so it lives on the
#   Previous Trips page with its committee settlement (history is comped so it shows under
#   monetization). Reproduces the real KPC 2026 books exactly so the settlement matches prod:
#     Projected revenue $13,460 (18 soldiers)   Total expenses $15,573   Deficit $2,113
#     fair_share = 2113 / 4 = $528
#   Expected settle-up (Sopranos name = KPC role):
#     Tony (owner,  "James") owes $468  ->  pays Silvio
#     Christopher (admin, "Pat") owes $203  ->  pays Silvio
#     Paulie (treasurer, "Joe") owes $129  ->  pays Silvio
#     Silvio (admin, "Tom") is owed $801 (the sole creditor)
# ============================================================================

abort("Refusing to run the Sopranos seed in production.") if Rails.env.production?

srand(1821)
PASSWORD = "longenoughpass1".freeze

puts "Wiping existing data..."
# delete_all (not destroy_all) skips model callbacks, including Golfer's last-owner guard,
# which otherwise aborts the cascade when a club's sole owner is removed and leaves the boss
# accounts behind. Child to parent so every foreign key stays satisfied. Dev-only hard reset.
[ Payment, GolferNight, GolferRound, TournamentAssignment, TournamentMatchupResult, Expense,
  BedAlertOptOut, TripUnlock, ClubUnlock, GolferTrip, Bed, Bedroom, House, Night, Round,
  TripFinancialSummary, Trip, Course, Golfer, Club, ConciergeInquiry, Account ].each(&:delete_all)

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
    # Pay two in full (trip_reminder_paid); leave the rest owing with no deposit (deposit_reminder).
    golfer_trip.mark_paid! if idx < 2
  end

  comp_unlocks(trip, %w[beds email_automation], owner) # beds reachable + reminders fire under monetization
  # beds intentionally left UNASSIGNED
  trip.activate!
  puts "  active: #{name} (beds UNASSIGNED, first night full, reminders armed)"
  trip
end

# The KPC-2026 exact-parity trip. Costs and expenses are forced to the real prod figures so the
# committee settlement reproduces prod exactly; the itinerary is illustrative only.
KPC_2026_COSTS = [ 125, 315, 315, 585, 585, 630, 630, 705, 750, 780, 900, 1020, 1020, 1020, 1020, 1020, 1020, 1020 ].freeze

def build_parity_trip(club, owner, treasurer, creditor, other_admin, soldiers)
  # starts_on in the past so the trip is already over (ended?): the finances page shows the
  # "Finalize expenses" button, and clicking it reveals the KPC-2026 parity settlement.
  trip = club.trips.create!(name: "Virginia Beach 2026", starts_on: Date.current - 2.months)
  nights, rounds = add_itinerary(trip, trip.starts_on, [ "Virginia Beach National", "Bay Creek Resort" ], 150, 140)

  [ owner, treasurer, creditor, other_admin ].each { |g| register(trip, g, nights, rounds) }

  soldiers.first(18).each_with_index do |golfer, idx|
    golfer_trip = GolferTrip.create!(golfer: golfer, trip: trip, is_full_trip: true)
    nights.each { |night| golfer.golfer_nights.create!(night: night) }
    rounds.each { |round| golfer.golfer_rounds.create!(round: round) }
    cost = KPC_2026_COSTS[idx]
    golfer_trip.update!(cost: cost, balance: cost) # forced to prod; itinerary math is not used here
    # The trip already happened, so most golfers are paid up; two stragglers still owe. Payments
    # do not affect the parity settlement (that keys off cost, not collected revenue).
    paid = idx < 16 ? cost : cost / 3
    golfer_trip.payments.create!(amount: paid, created_at: (trip.starts_on + 5).to_time) if paid.positive?
    golfer_trip.recompute_balance!
  end

  expenses = [
    [ owner,       "Tournament tech and scoring app", 60 ],
    [ treasurer,   "Event insurance",                630 ],
    [ treasurer,   "Welcome bags and shirts",       1320 ],
    [ treasurer,   "House rental",                  8303 ],
    [ treasurer,   "Thursday dinner",               1027 ],
    [ treasurer,   "Wednesday dinner",               723 ],
    [ treasurer,   "Tuesday dinner",                 728 ],
    [ treasurer,   "Friday closing dinner",          928 ],
    [ treasurer,   "Range balls and practice",       200 ],
    [ creditor,    "Carts and greens fees overage", 1329 ],
    [ other_admin, "Bar tab",                        325 ]
  ]
  expenses.each { |payer, description, amount| trip.expenses.create!(golfer: payer, description: description, amount: amount) }

  # Reflects the end state after the Part 5 finalize -> complete walkthrough: the books are
  # finalized and the trip is marked complete, so it lives on the Previous Trips page.
  trip.settle!
  trip.complete!
  puts "  completed: #{trip.name} (KPC-2026 parity, finalized + complete: revenue $#{trip.total_projected_revenue}, expenses $#{trip.total_expenses})"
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

north.update!(treasurer: paulie, treasurer_venmo: "@paulie-walnuts", treasurer_paypal: "paypal.me/paulie")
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

# Two completed trips: the first keeps history comped (reveals under monetization), the second
# is left locked so the Previous Trips teaser shows.
history_trip = build_completed_trip(north, "Atlantic City 2024", Date.new(2024, 6, 3),
                                    [ "Atlantic City Country Club", "Seaview Bay" ], [ tony, paulie, silvio, christopher ] + soldiers.first(12))
comp_unlocks(history_trip, %w[beds tournament history email_automation], tony)
build_completed_trip(north, "Myrtle Beach 2025", Date.new(2025, 6, 2),
                     [ "TPC Myrtle Beach", "Caledonia Golf & Fish Club" ], [ tony, paulie, silvio, christopher ] + soldiers.first(12))

# Premium showcase active trip (Stripe + paywall centerpiece). NOT the parity trip.
showcase = build_active_trip(north, "Scottsdale 2027", Date.new(2027, 5, 10),
                             [ "TPC Scottsdale", "Troon North" ], [ tony, paulie, silvio, christopher ], soldiers.first(12),
                             a_la_carte_rounds: 2) # opening two rounds are pay-at-the-course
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
BedAlertOptOut.create!(golfer: soldiers[8], trip: lake) # an unregistered soldier who opted out of bed-availability mail

# KPC-2026 exact-parity trip (its own clean trip, no card fee), finalized + completed per Part 5.
va_beach = build_parity_trip(north, tony, paulie, silvio, christopher, soldiers)
comp_unlocks(va_beach, %w[history], tony) # so the parity settlement shows on Previous Trips under monetization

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
