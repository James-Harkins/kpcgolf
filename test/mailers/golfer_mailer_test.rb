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
end
