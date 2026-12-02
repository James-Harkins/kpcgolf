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

  test "the finances page renders with the ledger" do
    login(@owner_acct)
    @gt.payments.create!(amount: 100)
    @gt.recompute_balance!
    get club_finances_path(@club, trip_id: @trip.id)
    assert_response :success
    assert_select "summary", text: /#{@member.display_name}/
  end
end
