require "test_helper"

class GolferMailerTest < ActionMailer::TestCase
  setup do
    @club = Club.create!(name: "Fairway Crew", treasurer_venmo: "@paulie", treasurer_paypal: "paypal.me/paulie")
    paulie = Golfer.create!(
      account: Account.create!(first_name: "Paulie Gualtieri", email: "paulie@example.com", password: "longenoughpass1"),
      club: @club, role: :admin, nickname: "Paulie"
    )
    @club.update!(treasurer: paulie)
    acct = Account.create!(first_name: "Tony Soprano", email: "tony@example.com", password: "longenoughpass1")
    @golfer = Golfer.create!(account: acct, club: @club, role: :default, nickname: "T")
    @trip = @club.trips.create!(name: "Myrtle 2026")
    @night = @trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    @round = @trip.rounds.create!(plays_on: Date.new(2026, 6, 2), cost: 80)
    @golfer.golfer_nights.create!(night: @night)
    @golfer.golfer_rounds.create!(round: @round)
    @gt = GolferTrip.create!(golfer: @golfer, trip: @trip, cost: 180, balance: 180)
  end

  test "trip_signup goes to the golfer with itinerary and pay details" do
    mail = GolferMailer.trip_signup(@gt)
    assert_equal [ "tony@example.com" ], mail.to
    assert_equal "You're in for Myrtle 2026", mail.subject
    body = mail.body.encoded
    assert_match "Paulie", body
    assert_match "@paulie", body
    assert_match "$180", body
  end

  test "signup_notification goes to the admin with the finances link" do
    admin_acct = Account.create!(first_name: "Carm", email: "carm@example.com", password: "longenoughpass1")
    admin = Golfer.create!(account: admin_acct, club: @club, role: :admin)

    mail = GolferMailer.signup_notification(admin, @gt)
    assert_equal [ "carm@example.com" ], mail.to
    assert_match "signed up for Myrtle 2026", mail.subject
    assert_match "/c/#{@club.slug}/finances", mail.body.encoded
  end

  test "payment_received shows the payment and remaining balance" do
    payment = @gt.payments.create!(amount: 100)
    @gt.recompute_balance!
    mail = GolferMailer.payment_received(@gt, payment)
    assert_equal [ "tony@example.com" ], mail.to
    body = mail.body.encoded
    assert_match "$100", body
    assert_match "$80", body
  end

  test "balance_paid confirms a zero balance" do
    @gt.mark_paid!
    mail = GolferMailer.balance_paid(@gt)
    assert_equal [ "tony@example.com" ], mail.to
    assert_equal "You're all paid up for Myrtle 2026", mail.subject
    assert_match "$0", mail.body.encoded
  end

  test "announcement renders the markdown body to the golfer" do
    mail = GolferMailer.announcement(@golfer, "Tee times are up", "Round one is **8:00 AM** sharp.")
    assert_equal [ "tony@example.com" ], mail.to
    assert_equal "Tee times are up", mail.subject
    body = mail.body.encoded
    assert_match "<strong>8:00 AM</strong>", body
    assert_match @club.name, body
  end

  test "pay instructions degrade gracefully when treasurer fields are blank" do
    @club.update!(treasurer: nil, treasurer_venmo: nil, treasurer_paypal: nil)
    mail = GolferMailer.trip_signup(@gt)
    assert_match "your trip treasurer", mail.body.encoded
  end

  test "balance_reminder stage 1 shows the balance figures and pay instructions" do
    @trip.update!(balance_due_date: Date.new(2026, 5, 15))
    mail = GolferMailer.balance_reminder(@golfer, @trip, 1)
    assert_equal [ "tony@example.com" ], mail.to
    assert_equal "Your Myrtle 2026 balance", mail.subject
    body = mail.body.encoded
    assert_match "$180", body        # the balance due
    assert_match "two months out", body
    assert_match "@paulie", body     # the treasurer pay instructions
  end

  test "balance_reminder stages carry their own subjects" do
    @trip.update!(balance_due_date: Date.new(2026, 5, 15))
    assert_equal "Myrtle 2026 is about six weeks away", GolferMailer.balance_reminder(@golfer, @trip, 2).subject
    assert_match "Friendly reminder", GolferMailer.balance_reminder(@golfer, @trip, 2).body.encoded
    assert_equal "One week until your Myrtle 2026 balance is due", GolferMailer.balance_reminder(@golfer, @trip, 3).subject
    assert_equal "Your Myrtle 2026 balance is due tomorrow", GolferMailer.balance_reminder(@golfer, @trip, 4).subject
  end

  test "balance_reminder stage 5 is just the youtube link, no figures" do
    @trip.update!(balance_due_date: Date.new(2026, 5, 15))
    mail = GolferMailer.balance_reminder(@golfer, @trip, 5)
    assert_equal "Your Myrtle 2026 balance is due today", mail.subject
    assert_match "youtube.com/watch?v=3XGAmPRxV48", mail.text_part.body.decoded
    assert_no_match(/Balance due/, mail.html_part.body.decoded)
  end

  test "deposit_reminder stage 1 shows the deposit figures and carries no holiday greeting" do
    @trip.update!(deposit_due_date: Date.new(2026, 5, 1))
    mail = GolferMailer.deposit_reminder(@golfer, @trip)
    assert_equal "Deposit time for Myrtle 2026", mail.subject
    body = mail.body.encoded
    assert_match "$90", body # 50% of 180
    assert_match "it's time to get your 50% deposit in", body
    assert_no_match(/Merry Christmas/, body)
  end

  test "deposit_reminder stages 2 and 3 carry their own subjects and greetings" do
    @trip.update!(deposit_due_date: Date.new(2026, 5, 1))
    week = GolferMailer.deposit_reminder(@golfer, @trip, 2)
    assert_equal "Ten days left on your Myrtle 2026 deposit", week.subject
    assert_match "Merry Christmas", week.body.encoded

    eve = GolferMailer.deposit_reminder(@golfer, @trip, 3)
    assert_equal "Last day before the Myrtle 2026 deposit deadline", eve.subject
    assert_match "Happy New Year", eve.body.encoded
  end

  test "deposit_final_call body is just the youtube link, no figures" do
    @trip.update!(deposit_due_date: Date.new(2026, 5, 1))
    mail = GolferMailer.deposit_final_call(@golfer, @trip)
    assert_equal "Deposit due today for Myrtle 2026", mail.subject
    text = mail.text_part.body.decoded
    assert_match "youtube.com/watch?v=3XGAmPRxV48", text
    assert_no_match(/Still owed/, mail.html_part.body.decoded)
  end

  test "bed_availability carries a register link and a per-golfer opt-out link" do
    bedroom = @trip.houses.create!(name: "Main").bedrooms.create!(name: "Room 1")
    bedroom.beds.create!(capacity: 2, rank: 1)
    mail = GolferMailer.bed_availability(@golfer, @trip)
    assert_equal [ "tony@example.com" ], mail.to
    html = mail.html_part.body.decoded
    assert_match "/c/#{@club.slug}/trips/#{@trip.id}/register", html
    assert_match "/bed_alerts/opt_out", html
  end

  test "bed_count_report goes to an admin with the bed-assignments link" do
    admin = Golfer.create!(account: Account.create!(first_name: "Sil", email: "sil@example.com", password: "longenoughpass1"), club: @club, role: :admin)
    mail = GolferMailer.bed_count_report(admin, @trip)
    assert_equal [ "sil@example.com" ], mail.to
    assert_match "/c/#{@club.slug}/trips/#{@trip.id}/bed_assignments", mail.html_part.body.decoded
  end

  test "bed_count_report flags an oversubscribed night as over capacity" do
    @trip.houses.create!(name: "H").bedrooms.create!(name: "B").beds.create!(capacity: 1, rank: 1)
    # @golfer already occupies @night; a reserved admin on top pushes it over the single spot.
    admin = Golfer.create!(account: Account.create!(first_name: "Sil", email: "sil2@example.com", password: "longenoughpass1"), club: @club, role: :admin)
    GolferTrip.create!(golfer: admin, trip: @trip, reserved_all_week: true, cost: 0, balance: 0)

    mail = GolferMailer.bed_count_report(admin, @trip)
    assert_match "over capacity", mail.html_part.body.decoded
    assert_match "over capacity", mail.text_part.body.decoded
  end

  test "trip_signup warns the golfer when they are self-lodging on a full night" do
    gt = self_lodging_gt
    mail = GolferMailer.trip_signup(gt)
    assert_match "arrange your own lodging", mail.html_part.body.decoded
    assert_match "arrange your own lodging", mail.text_part.body.decoded
  end

  test "signup_notification tells admins which golfer is self-lodging" do
    gt = self_lodging_gt
    admin = Golfer.create!(account: Account.create!(first_name: "Carm", email: "carm2@example.com", password: "longenoughpass1"), club: @club, role: :admin)
    mail = GolferMailer.signup_notification(admin, gt)
    body = mail.html_part.body.decoded
    assert_match "is arranging his own lodging", body
    assert_match "Selfie", body
  end

  test "trip_signup has no lodging warning when the golfer has a bed" do
    assert_no_match(/own lodging/, GolferMailer.trip_signup(@gt).html_part.body.decoded)
  end

  private

  # A registration in the self-lodging scenario: plays a round on a night the house is
  # full, with no bed of their own. Reuses @night (filled below) as the full night.
  def self_lodging_gt
    @trip.houses.create!(name: "Main").bedrooms.create!(name: "R1").beds.create!(capacity: 1, rank: 1)
    # @golfer already occupies @night in setup, so with a single capacity-1 bed it is full.
    day1_round = @trip.rounds.create!(plays_on: @night.stay_on, cost: 50)

    acct = Account.create!(first_name: "Gigi Cestone", email: "gigi@example.com", password: "longenoughpass1")
    golfer = Golfer.create!(account: acct, club: @club, role: :default, nickname: "Selfie")
    golfer.golfer_rounds.create!(round: day1_round) # plays the round, books no night
    GolferTrip.create!(golfer: golfer, trip: @trip, cost: 50, balance: 50)
  end
end
