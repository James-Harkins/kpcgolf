require "test_helper"

class PaymentsTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "Club A")
    @owner_acct = Account.create!(first_name: "O", email: "o@example.com", password: @pw)
    @owner = Golfer.create!(account: @owner_acct, club: @club, role: :owner)
    @member_acct = Account.create!(first_name: "M", email: "m@example.com", password: @pw)
    @member = Golfer.create!(account: @member_acct, club: @club, role: :default)

    @trip = @club.trips.create!(name: "2026")
    @trip.activate!
    @gt = GolferTrip.create!(golfer: @member, trip: @trip, cost: 300, balance: 300)
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "the payments tab logs every golfer payment, newest first, with a total" do
    other = Golfer.create!(account: Account.create!(first_name: "P", email: "p@example.com", password: @pw), club: @club, role: :default)
    other_gt = GolferTrip.create!(golfer: other, trip: @trip, cost: 200, balance: 200)
    @gt.payments.create!(amount: 100, created_at: 3.days.ago)
    other_gt.payments.create!(amount: 50, created_at: 1.day.ago)
    @gt.payments.create!(amount: -25, created_at: Time.current) # a return
    login(@owner_acct)

    get club_finances_path(@club, trip_id: @trip.id)
    assert_response :success
    assert_select "button[data-tab='payments']", text: /Payments \(3\)/

    rows = css_select("div[data-tab='payments'] .subcard")
    assert_equal 3, rows.size
    # Newest first: today's return, then yesterday's $50, then the 3-days-ago $100.
    assert_match(/25/, rows[0].text)
    assert_match "return", rows[0].text
    assert_match(/\$50\b/, rows[1].text)
    assert_match(/\$100\b/, rows[2].text)
    assert_match "Total collected $125", response.body # 100 + 50 - 25
  end

  test "finances card flags a late deposit, renders owed in red, and collapses payment history" do
    @trip.update!(deposit_due_date: Date.current - 1)
    @gt.payments.create!(amount: 150) # meets the 150 deposit, but after the deadline
    @gt.recompute_balance!
    login(@owner_acct)

    get club_finances_path(@club, trip_id: @trip.id)
    assert_response :success
    card = "#gt-#{@gt.id}"
    assert_select "#{card} .badge-warn", text: "late", count: 2 # collapsed summary + expanded body
    assert_select "#{card} strong.text-red-600"                 # owed amount in red
    assert_select "#{card} summary", text: /Payment history \(1\)/
  end

  test "recording a payment recomputes balance and is_paid" do
    login(@owner_acct)
    post club_golfer_trip_payments_path(@club, @gt), params: { amount: 100 }
    @gt.reload
    assert_equal 100, @gt.total_paid
    assert_equal 200, @gt.balance
    assert_not @gt.is_paid

    post club_golfer_trip_payments_path(@club, @gt), params: { amount: 200 }
    @gt.reload
    assert_equal 0, @gt.balance
    assert @gt.is_paid
  end

  test "a return is stored as a negative row and un-settles the balance" do
    login(@owner_acct)
    @gt.payments.create!(amount: 300)
    @gt.recompute_balance!
    assert @gt.reload.is_paid

    post club_golfer_trip_payments_path(@club, @gt), params: { amount: 50, direction: "return" }
    @gt.reload
    assert_equal 250, @gt.total_paid
    assert_equal 50, @gt.balance
    assert_not @gt.is_paid
  end

  test "a return cannot exceed the amount already paid" do
    login(@owner_acct)
    @gt.payments.create!(amount: 300)
    @gt.recompute_balance!

    assert_no_difference "@gt.payments.count" do
      post club_golfer_trip_payments_path(@club, @gt), params: { amount: 600, direction: "return" }
    end
    assert_match(/can't be more than/i, flash[:alert])
    @gt.reload
    assert_equal 300, @gt.total_paid
    assert_equal 0, @gt.balance
  end

  test "editing a payment into an overdrawing return is rejected" do
    login(@owner_acct)
    payment = @gt.payments.create!(amount: 100)
    @gt.recompute_balance!

    patch club_golfer_trip_payment_path(@club, @gt, payment), params: { amount: 200, direction: "return" }
    assert_match(/can't be more than/i, flash[:alert])
    assert_equal 100, payment.reload.amount
  end

  test "a return down to exactly zero is allowed" do
    login(@owner_acct)
    @gt.payments.create!(amount: 300)
    @gt.recompute_balance!

    assert_difference "@gt.payments.count", 1 do
      post club_golfer_trip_payments_path(@club, @gt), params: { amount: 300, direction: "return" }
    end
    @gt.reload
    assert_equal 0, @gt.total_paid
    assert_equal 300, @gt.balance
  end

  test "mark paid settles the full remaining balance" do
    login(@owner_acct)
    @gt.payments.create!(amount: 120)
    @gt.recompute_balance!

    patch mark_paid_club_golfer_trip_path(@club, @gt)
    @gt.reload
    assert_equal 300, @gt.total_paid
    assert_equal 0, @gt.balance
    assert @gt.is_paid
  end

  test "editing and deleting a payment each recompute" do
    login(@owner_acct)
    payment = @gt.payments.create!(amount: 100)
    @gt.recompute_balance!

    patch club_golfer_trip_payment_path(@club, @gt, payment), params: { amount: 250 }
    @gt.reload
    assert_equal 250, payment.reload.amount
    assert_equal 50, @gt.balance

    delete club_golfer_trip_payment_path(@club, @gt, payment)
    @gt.reload
    assert_equal 0, @gt.payments.count
    assert_equal 300, @gt.balance
  end

  test "a non-positive amount is rejected" do
    login(@owner_acct)
    assert_no_difference "@gt.payments.count" do
      post club_golfer_trip_payments_path(@club, @gt), params: { amount: 0 }
    end
    assert_redirected_to club_finances_path(@club, trip_id: @trip.id, anchor: "gt-#{@gt.id}")
  end

  test "a default member cannot touch the ledger" do
    login(@member_acct)
    assert_no_difference "@gt.payments.count" do
      post club_golfer_trip_payments_path(@club, @gt), params: { amount: 100 }
    end
    assert_redirected_to club_dashboard_path(@club)
  end

  test "an admin of another club cannot reach this club's ledger" do
    other_acct = Account.create!(first_name: "X", email: "x@example.com", password: @pw)
    other_club = Club.create!(name: "Club B")
    Golfer.create!(account: other_acct, club: other_club, role: :owner)
    login(other_acct)

    assert_no_difference "@gt.payments.count" do
      post club_golfer_trip_payments_path(@club, @gt), params: { amount: 100 }
    end
    assert_response :not_found
  end

  test "deleting a reservation with no payments clears nights, rounds, and the golfer_trip" do
    night = @trip.nights.create!(stay_on: Date.new(2026, 7, 1), cost: 100)
    round = @trip.rounds.create!(plays_on: Date.new(2026, 7, 1), cost: 100)
    @member.golfer_nights.create!(night: night)
    @member.golfer_rounds.create!(round: round)
    login(@owner_acct)

    assert_difference -> { GolferTrip.count }, -1 do
      delete club_golfer_trip_path(@club, @gt)
    end
    assert_redirected_to club_finances_path(@club, trip_id: @trip.id)
    assert_equal 0, @member.golfer_nights.where(night_id: @trip.nights.select(:id)).count
    assert_equal 0, @member.golfer_rounds.where(round_id: @trip.rounds.select(:id)).count
  end

  test "deleting a reservation is refused while payments are on file" do
    @gt.payments.create!(amount: 50)
    @gt.recompute_balance!
    login(@owner_acct)

    assert_no_difference -> { GolferTrip.count } do
      delete club_golfer_trip_path(@club, @gt)
    end
    assert_redirected_to club_finances_path(@club, trip_id: @trip.id)
    assert_match(/payments on file/, flash[:alert])
  end

  test "deleting a reservation is refused once the trip is completed" do
    @trip.update!(completed: true)
    login(@owner_acct)
    assert_no_difference -> { GolferTrip.count } do
      delete club_golfer_trip_path(@club, @gt)
    end
    assert_redirected_to club_finances_path(@club, trip_id: @trip.id)
  end

  test "a default member cannot delete a reservation" do
    login(@member_acct)
    assert_no_difference -> { GolferTrip.count } do
      delete club_golfer_trip_path(@club, @gt)
    end
    assert_redirected_to club_dashboard_path(@club)
  end

  test "an admin of another club cannot delete this club's reservation" do
    other_acct = Account.create!(first_name: "X", email: "xx@example.com", password: @pw)
    other_club = Club.create!(name: "Club B")
    Golfer.create!(account: other_acct, club: other_club, role: :owner)
    login(other_acct)
    assert_no_difference -> { GolferTrip.count } do
      delete club_golfer_trip_path(@club, @gt)
    end
    assert_response :not_found
  end

  test "the finances page renders with the ledger" do
    login(@owner_acct)
    @gt.payments.create!(amount: 100)
    @gt.recompute_balance!
    get club_finances_path(@club, trip_id: @trip.id)
    assert_response :success
    assert_select "summary", text: /#{@member.display_name}/
  end

  test "owner edits a golfer's trip selections and the cost recomputes" do
    @trip.update!(first_night_free: false)
    n1 = @trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    n2 = @trip.nights.create!(stay_on: Date.new(2026, 6, 2), cost: 100)
    @member.golfer_nights.create!(night: n1)
    @gt.reprice!
    assert_equal 100, @gt.reload.cost
    login(@owner_acct)

    patch club_golfer_trip_path(@club, @gt), params: { nights: [ n1.id, n2.id ] }
    assert_redirected_to club_finances_path(@club, trip_id: @trip.id, anchor: "gt-#{@gt.id}")
    assert_equal 200, @gt.reload.cost
    assert_equal 2, @member.golfer_nights.where(night_id: @trip.nights.ids).count
  end

  test "editing a reservation is blocked when the trip is settled" do
    n1 = @trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    @trip.update!(settled: true)
    login(@owner_acct)

    patch club_golfer_trip_path(@club, @gt), params: { nights: [ n1.id ] }
    assert_redirected_to club_finances_path(@club, trip_id: @trip.id, anchor: "gt-#{@gt.id}")
    assert_equal 300, @gt.reload.cost
  end
end
