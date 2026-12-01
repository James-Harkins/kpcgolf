# Development scenario for manual testing of the planner and the bed engine. A single club
# with an active, upcoming trip: owners/admins who ride free and reserve all week, default
# golfers spread across every bed-priority tier by backdated deposits, and a house with
# ranked beds left mostly unassigned so the assignment flow and week grid have something to
# chew on. Destructive and idempotent: it wipes the demo club and rebuilds it. Never prod.
if Rails.env.production?
  puts "Refusing to seed in production."
else
  password = "password1234"
  deadline = Date.new(2027, 5, 1)
  night_dates = [ Date.new(2027, 6, 11), Date.new(2027, 6, 12), Date.new(2027, 6, 13) ]

  # Owners/admins ride free and reserve all week. Default golfers land in a deposit tier:
  # :on_time (tier 1), :late (tier 2), :unmet (tier 3).
  staff = [
    [ "Tony Soprano",          "tony@example.com",  :owner ],
    [ "Christopher Moltisanti", "chris@example.com", :admin ],
    [ "Silvio Dante",          "sil@example.com",   :admin ]
  ]
  roster = [
    [ "Furio Giunta",     "furio@example.com",  :on_time ],
    [ "Bobby Baccalieri", "bobby@example.com",  :on_time ],
    [ "Paulie Gualtieri", "paulie@example.com", :on_time ],
    [ "Vito Spatafore",   "vito@example.com",   :late ],
    [ "Richie Aprile",    "richie@example.com", :late ],
    [ "Ralph Cifaretto",  "ralph@example.com",  :unmet ],
    [ "Artie Bucco",      "artie@example.com",  :unmet ],
    [ "Davey Scatino",    "davey@example.com",  :unmet ]
  ]

  # Idempotent: accounts are global and survive a club destroy, so clear them by email too.
  Club.find_by(slug: "fairway-mafia")&.destroy
  Account.where(email: (staff + roster).map { |person| person[1] }).destroy_all

  club = Club.create!(
    name: "Fairway Mafia",
    treasurer_name: "Paulie", treasurer_venmo: "@paulie-walnuts",
    treasurer_paypal: "paypal.me/paulie", treasurer_email: "paulie@example.com"
  )

  make_member = lambda do |name, email, role|
    account = Account.create!(name: name, email: email, password: password)
    Golfer.create!(account: account, club: club, role: role, nickname: name.split.first)
  end

  trip = club.trips.create!(name: "KPC Open 2027", deposit_due_date: deadline, starts_on: night_dates.first)
  trip.activate!

  nights = night_dates.map { |d| trip.nights.create!(stay_on: d, cost: 120) }
  round1 = trip.rounds.create!(plays_on: night_dates.first, cost: 90, tee_time: "9:10 AM")
  round2 = trip.rounds.create!(plays_on: night_dates.second, cost: 90, tee_time: "9:20 AM")

  staff.each do |name, email, role|
    golfer = make_member.call(name, email, role)
    nights.each { |n| golfer.golfer_nights.create!(night: n) }
    golfer.golfer_trips.create!(trip: trip, cost: 0, balance: 0, is_paid: true, reserved_all_week: true)
  end

  roster.each do |name, email, deposit_status|
    golfer = make_member.call(name, email, :default)
    nights.each { |n| golfer.golfer_nights.create!(night: n) }
    [ round1, round2 ].each { |r| golfer.golfer_rounds.create!(round: r) }

    golfer_trip = golfer.golfer_trips.create!(trip: trip, is_full_trip: true)
    cost = golfer.trip_net_total_cost(trip.id)
    golfer_trip.update!(cost: cost, balance: cost)

    case deposit_status
    when :on_time
      golfer_trip.payments.create!(amount: golfer_trip.deposit_amount, created_at: deadline - 10.days)
    when :late
      golfer_trip.payments.create!(amount: golfer_trip.deposit_amount, created_at: deadline + 10.days)
    end
    golfer_trip.recompute_balance!
  end

  # A house with ranked beds, left unassigned so the assignment flow has work to do.
  house = trip.houses.create!(name: "The Lodge", address: "1 Pinehurst Way", url: "https://example.com/lodge")
  master = house.bedrooms.create!(name: "Master")
  bunk   = house.bedrooms.create!(name: "Bunk Room")
  master.beds.create!(description: "King", capacity: 2, rank: 1)
  master.beds.create!(description: "Queen", capacity: 2, rank: 2)
  bunk.beds.create!(description: "Twin A", capacity: 1, rank: 3)
  bunk.beds.create!(description: "Twin B", capacity: 1, rank: 4)
  bunk.beds.create!(description: "Bunk (top/bottom)", capacity: 2, rank: 5)

  # A second, overflow house, so the week grid shows multiple houses.
  cottage = trip.houses.create!(name: "The Cottage", address: "2 Pinehurst Way")
  cottage_room = cottage.bedrooms.create!(name: "Loft")
  cottage_room.beds.create!(description: "Queen", capacity: 2, rank: 6)
  cottage_room.beds.create!(description: "Pullout", capacity: 2, rank: 7)

  puts "Seeded club '#{club.name}' at /c/#{club.slug} (owner tony@example.com / #{password})."
  puts "Active trip '#{trip.name}' with #{trip.total_bed_spots} bed spots across #{club.golfers.count} golfers."
end
