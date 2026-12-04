require "test_helper"

class ExpensesTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "Club A")
    @owner_acct = Account.create!(first_name: "Owner", email: "owner@example.com", password: @pw)
    @owner = Golfer.create!(account: @owner_acct, club: @club, role: :owner)
    @member_acct = Account.create!(first_name: "Member", email: "member@example.com", password: @pw)
    @member = Golfer.create!(account: @member_acct, club: @club, role: :default)
    @trip = @club.trips.create!(name: "2026")
    @trip.activate!
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "an admin adds an expense paid by a committee member" do
    login(@owner_acct)
    assert_difference "Expense.count", 1 do
      post club_trip_expenses_path(@club, @trip), params: { expense: { description: "House", amount: 900, golfer_id: @owner.id } }
    end
    assert_redirected_to club_trip_expenses_path(@club, @trip)
  end

  test "an expense cannot be assigned to a non-committee golfer" do
    login(@owner_acct)
    assert_no_difference "Expense.count" do
      post club_trip_expenses_path(@club, @trip), params: { expense: { description: "House", amount: 900, golfer_id: @member.id } }
    end
  end

  test "the settlement renders only after expenses are finalized" do
    login(@owner_acct)
    @trip.nights.create!(stay_on: Date.current - 1, cost: 100) # trip is over
    @trip.expenses.create!(golfer: @owner, description: "House", amount: 900)

    get club_finances_path(@club, trip_id: @trip.id)
    assert_response :success
    assert_no_match "Settle up", response.body # not finalized: placeholder only

    @trip.settle!
    get club_finances_path(@club, trip_id: @trip.id)
    assert_match "Settle up", response.body # finalized: the settlement renders
  end

  test "the finances expense list is ordered largest first" do
    login(@owner_acct)
    @trip.expenses.create!(golfer: @owner, description: "Small bar tab", amount: 120)
    @trip.expenses.create!(golfer: @owner, description: "House rental", amount: 9000)
    @trip.expenses.create!(golfer: @owner, description: "Dinner", amount: 700)

    get club_finances_path(@club, trip_id: @trip.id)
    body = response.body
    assert_operator body.index("House rental"), :<, body.index("Dinner")
    assert_operator body.index("Dinner"), :<, body.index("Small bar tab")
  end

  test "a default golfer cannot manage expenses" do
    login(@member_acct)
    get club_trip_expenses_path(@club, @trip)
    assert_redirected_to club_dashboard_path(@club)
  end

  test "another club's admin gets 404 on expenses" do
    other = Club.create!(name: "Club B")
    other_acct = Account.create!(first_name: "O", email: "o@example.com", password: @pw)
    Golfer.create!(account: other_acct, club: other, role: :owner)
    login(other_acct)
    get "/c/#{@club.slug}/trips/#{@trip.id}/expenses"
    assert_response :not_found
  end
end
