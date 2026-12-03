# Two-club demo scenario: the DiMeo (North Jersey) and Lupertazzi (New York) families,
# each run by its boss, with historical completed trips (houses, beds, tournaments,
# scores) plus one upcoming active trip. Dev/demo only; destructive (wipes the DB).
#
# Run: RBENV_VERSION=3.4.10 rbenv exec ruby bin/rails runner db/seeds/sopranos.rb
abort("Refusing to run the Sopranos seed in production.") if Rails.env.production?

srand(1821)
PASSWORD = "longenoughpass1".freeze

puts "Wiping existing data..."
# delete_all (not destroy_all) skips model callbacks, including Golfer's last-owner guard,
# which otherwise aborts the cascade when a club's sole owner is removed and leaves the boss
# accounts behind. Child to parent so every foreign key stays satisfied. Dev-only hard reset.
[ Payment, GolferNight, GolferRound, TournamentAssignment, TournamentMatchupResult, Expense,
  BedAlertOptOut, TripUnlock, GolferTrip, Bed, Bedroom, House, Night, Round,
  TripFinancialSummary, Trip, Course, Golfer, Club, Account ].each(&:delete_all)

def make_golfer(club, full, nick, local, domain, role)
  first, last = full.split(/\s+/, 2)
  account = Account.create!(first_name: first, last_name: last, email: "#{local}@#{domain}", password: PASSWORD)
  Golfer.create!(account: account, club: club, nickname: nick, role: role)
end

def build_house(trip, golfers)
  house = trip.houses.create!(name: "#{trip.name.split.first} House", address: "1 Fairway Drive", url: "https://www.airbnb.com")
  rank = 1
  master = house.bedrooms.create!(name: "Master Suite")
  master.beds.create!(description: "King, private bath", capacity: 1, rank: rank)
  rank += 1
  golfers.drop(1).each_slice(2).with_index do |_pair, i|
    bedroom = house.bedrooms.create!(name: "Bedroom #{i + 2}")
    bedroom.beds.create!(description: "Two queens", capacity: 2, rank: rank)
    rank += 1
  end
  house
end

def assign_beds(trip)
  slots = trip.beds.order(:rank).flat_map { |bed| Array.new(bed.capacity, bed) }
  trip.bed_priority_order.each_with_index do |golfer_trip, i|
    golfer_trip.update!(bed: slots[i]) if slots[i]
  end
end

# Realistic committee expenses, modeled on the real KPC 2026 books: expenses slightly
# exceed golfer revenue so each committee member nets ~$500 out of pocket (varies a bit
# per trip). The owner is the treasurer and fronts the big stuff (house, dinners).
def seed_expenses(trip, committee, revenue)
  per_admin = [ 410, 475, 520, 560 ].sample
  target = revenue + committee.size * per_admin
  owner = committee.find(&:owner?) || committee.first
  others = committee.reject { |g| g == owner }

  items = [
    [ "House rental", (target * 0.56).round, owner ],
    [ "Tuesday dinner", (target * 0.085).round, owner ],
    [ "Wednesday dinner", (target * 0.07).round, owner ],
    [ "Thursday dinner", (target * 0.075).round, owner ],
    [ "Friday closing dinner", (target * 0.09).round, owner ],
    [ "Bar tabs", (target * 0.06).round, others[0] || owner ],
    [ "Carts and greens fees overage", (target * 0.04).round, others[1] || others[0] || owner ]
  ]
  items << [ "Misc, tips, and supplies", target - items.sum { |_, amount, _| amount }, owner ]

  items.each do |description, amount, payer|
    trip.expenses.create!(golfer: payer, description: description, amount: amount) if amount.positive?
  end
end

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

def add_itinerary(trip, start, course_names, night_cost, round_cost)
  region = trip.name.sub(/\s+\d{4}\z/, "")
  courses = course_names.map { |name| trip.club.courses.find_or_create_by!(name: name) { |c| c.region = region } }
  nights = (0..3).map { |i| trip.nights.create!(stay_on: start + i, cost: night_cost) }
  rounds = (0..3).map do |i|
    trip.rounds.create!(plays_on: start + i, course: courses[i % courses.size], cost: round_cost,
                        tee_time: format("%02d:30", 8 + i), is_tournament_round: i >= 2)
  end
  [ nights, rounds ]
end

def run_tournament(trip, golfers, rounds)
  non_tournament = rounds.reject(&:is_tournament_round)
  golfers.each do |golfer|
    non_tournament.each { |round| golfer.golfer_rounds.find_by(round: round).update!(score: rand(74..101)) }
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

def build_completed_trip(club, name, start, course_names, golfers)
  trip = club.trips.create!(name: name, deposit_due_date: start - 21)
  nights, rounds = add_itinerary(trip, start, course_names, 160, 135)
  build_house(trip, golfers)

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
  trip.complete! # marks complete and freezes the financial snapshot
  puts "  #{name}: #{golfers.size} golfers, tournament + beds set, paid up."
  trip
end

# Comp a mix of premium unlocks so the paywall demos with MONETIZATION_ENABLED=true: some
# trips fully unlocked, some left locked to show the upsell and the history teaser.
def comp_unlocks(trip, features, by)
  features.each do |feature|
    trip.trip_unlocks.find_or_create_by!(feature: feature.to_s) do |unlock|
      unlock.comped = true
      unlock.price_cents = 0
      unlock.purchased_at = Time.current
      unlock.purchased_by = by
    end
  end
end

def build_active_trip(club, name, start, course_names, golfers)
  trip = club.trips.create!(name: name, deposit_due_date: Date.current + 20)
  nights, rounds = add_itinerary(trip, start, course_names, 175, 150)
  build_house(trip, golfers)

  golfers.each_with_index do |golfer, idx|
    golfer_trip = register(trip, golfer, nights, rounds)
    next if golfer.admin_or_owner?

    case idx % 4
    when 1 then golfer_trip.payments.create!(amount: golfer_trip.cost)            # paid in full
    when 2 then golfer_trip.payments.create!(amount: golfer_trip.deposit_amount)  # deposit met
    when 3 then golfer_trip.payments.create!(amount: golfer_trip.deposit_amount / 2) # partial, deposit unmet
    end
    golfer_trip.recompute_balance!
  end

  trip.activate!
  puts "  #{name}: active, registration open, beds entered but unassigned."
  trip
end

ROSTERS = {
  "North Jersey" => { domain: "dimeo.test", members: [
    [ "Tony Soprano", "Tony", "tony", :owner ],
    [ "Christopher Moltisanti", "Christopher", "christopher", :default ],
    [ "Peter Gualtieri", "Paulie Walnuts", "paulie", :admin ],
    [ "Silvio Dante", "Silvio", "silvio", :admin ],
    [ "Bobby Baccalieri", "Bobby Bacala", "bobby", :default ],
    [ "Ralph Cifaretto", "Ralphie", "ralph", :default ],
    [ "Furio Giunta", "Furio", "furio", :default ],
    [ "Vito Spatafore", "Vito", "vito", :default ],
    [ "Richie Aprile", "Richie", "richie", :default ],
    [ "Eugene Pontecorvo", "Eugene", "eugene", :default ],
    [ "Patsy Parisi", "Patsy", "patsy", :default ],
    [ "Salvatore Bonpensiero", "Big Pussy", "pussy", :default ],
    [ "Gigi Cestone", "Gigi", "gigi", :default ]
  ] },
  "New York" => { domain: "lupertazzi.test", members: [
    [ "Carmine Lupertazzi", "Carmine", "carmine", :owner ],
    [ "John Sacrimoni", "Johnny Sack", "johnny", :admin ],
    [ "Phil Leotardo", "Phil", "phil", :admin ],
    [ "Carmine Lupertazzi Jr.", "Little Carmine", "carmine.jr", :default ],
    [ "Billy Leotardo", "Billy", "billy", :default ],
    [ "Gerry Torciano", "Gerry", "gerry", :default ],
    [ "Rusty Millio", "Rusty", "rusty", :default ],
    [ "Angelo Garepe", "Angelo", "angelo", :default ],
    [ "Butch DeConcini", "Butch", "butch", :default ],
    [ "Faustino Santoro", "Doc", "doc", :default ]
  ] }
}.freeze

# The fifth element is the premium features comped on that trip (a mix so the moat demos
# both unlocked and locked states once MONETIZATION_ENABLED is turned on).
TRIPS = {
  "North Jersey" => [
    [ :completed, "Atlantic City 2024", Date.new(2024, 6, 3), [ "Atlantic City Country Club", "Seaview Bay" ], %w[beds tournament history email_automation] ],
    [ :completed, "Myrtle Beach 2025", Date.new(2025, 6, 2), [ "TPC Myrtle Beach", "Caledonia Golf & Fish Club" ], [] ],
    [ :active,    "Scottsdale 2027",   Date.new(2027, 5, 10), [ "TPC Scottsdale", "Troon North" ], %w[beds tournament payments] ]
  ],
  "New York" => [
    [ :completed, "Hilton Head 2024", Date.new(2024, 5, 20), [ "Harbour Town Golf Links", "Palmetto Dunes" ], %w[tournament history] ],
    [ :completed, "Pinehurst 2025",   Date.new(2025, 5, 19), [ "Pinehurst No. 2", "Pinehurst No. 4" ], [] ],
    [ :active,    "Pebble Beach 2027", Date.new(2027, 5, 17), [ "Pebble Beach Golf Links", "Spyglass Hill" ], %w[tournament email_automation] ]
  ]
}.freeze

ROSTERS.each do |club_name, data|
  puts "\n#{club_name} (#{data[:domain]})"
  club = Club.create!(name: club_name)
  golfers = data[:members].map { |full, nick, local, role| make_golfer(club, full, nick, local, data[:domain], role) }
  club.update!(treasurer: golfers.first, treasurer_venmo: "@#{data[:domain].split('.').first}", treasurer_paypal: "paypal.me/#{data[:domain].split('.').first}")
  # North Jersey has connected Stripe, so its golfers see the Pay by card button on the active
  # trip (card payments is unlocked there). A fake account id; clicking needs real keys.
  club.update!(stripe_account_id: "acct_demo_#{club.slug}", stripe_charges_enabled: true) if club_name == "North Jersey"

  owner = golfers.find(&:owner?)
  TRIPS.fetch(club_name).each do |kind, name, start, courses, unlocks|
    trip =
      if kind == :completed
        build_completed_trip(club, name, start, courses, golfers)
      else
        build_active_trip(club, name, start, courses, golfers)
      end
    comp_unlocks(trip, unlocks, owner)
  end
end

puts "\nDone. Two clubs seeded:"
Club.find_each do |club|
  puts "  #{club.name}  ->  kpc.golf/c/#{club.slug}  (boss: #{club.owner.display_name} / #{club.owner.email}, pass: #{PASSWORD})"
end
