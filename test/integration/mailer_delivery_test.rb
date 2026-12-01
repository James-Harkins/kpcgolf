require "test_helper"

class MailerDeliveryTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "Club A", treasurer_name: "Paulie", treasurer_venmo: "@paulie")
    @owner_acct = Account.create!(name: "Owner", email: "owner@example.com", password: @pw)
    @owner = Golfer.create!(account: @owner_acct, club: @club, role: :owner)

    @trip = @club.trips.create!(name: "2026")
    @night = @trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    @round = @trip.rounds.create!(plays_on: Date.new(2026, 6, 2), cost: 100)
    @trip.activate!

    @member_acct = Account.create!(name: "Member", email: "member@example.com", password: @pw)
    @member = Golfer.create!(account: @member_acct, club: @club, role: :default)
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "registering a non-admin golfer emails the golfer and notifies the owner" do
    login(@member_acct)
    assert_enqueued_email_with GolferMailer, :trip_signup, args: ->(a) { a[0].golfer == @member } do
      assert_enqueued_email_with GolferMailer, :signup_notification, args: ->(a) { a[0] == @owner } do
        post club_register_path(@club), params: { nights: [ @night.id ], rounds: [ @round.id ] }
      end
    end
  end

  test "recording a payment emails the golfer" do
    gt = GolferTrip.create!(golfer: @member, trip: @trip, cost: 200, balance: 200)
    login(@owner_acct)
    assert_enqueued_email_with GolferMailer, :payment_received, args: ->(a) { a[0] == gt } do
      post club_golfer_trip_payments_path(@club, gt), params: { amount: 50 }
    end
  end

  test "zeroing a balance emails the golfer the paid-up note" do
    gt = GolferTrip.create!(golfer: @member, trip: @trip, cost: 200, balance: 200)
    login(@owner_acct)
    assert_enqueued_email_with GolferMailer, :balance_paid, args: ->(a) { a[0] == gt } do
      post club_golfer_trip_payments_path(@club, gt), params: { amount: 200 }
    end
  end

  test "a return does not send a payment-received email" do
    gt = GolferTrip.create!(golfer: @member, trip: @trip, cost: 200, balance: 200)
    login(@owner_acct)
    assert_no_enqueued_emails do
      post club_golfer_trip_payments_path(@club, gt), params: { amount: 50, direction: "return" }
    end
  end

  test "mark paid emails the paid-up note" do
    gt = GolferTrip.create!(golfer: @member, trip: @trip, cost: 200, balance: 200)
    login(@owner_acct)
    assert_enqueued_email_with GolferMailer, :balance_paid, args: ->(a) { a[0] == gt } do
      patch mark_paid_club_golfer_trip_path(@club, gt)
    end
  end
end
