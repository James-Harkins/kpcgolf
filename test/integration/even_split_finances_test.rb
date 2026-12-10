require "test_helper"

# The display layer for even_split trips: the finances page settles the whole club (committee
# included, no treasurer offset) and drops the KPC-only framing, and expenses can be credited
# to any participant, not just the committee.
class EvenSplitFinancesTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "Commie Crew")
    @owner = make_golfer("Tony", :owner)
    @ada = make_golfer("Ada", :default)
    @bo = make_golfer("Bo", :default)
    # Dates in the past so the trip is ended? and can be finalized.
    @trip = @club.trips.create!(name: "Split", planning_format: :even_split,
                                even_split_basis: :budget, budget_cents: 300_000)
    @trip.activate!
    @trip.nights.create!(stay_on: Date.new(2020, 6, 1), cost: 100)

    [ @owner, @ada, @bo ].each { |g| GolferTrip.create!(golfer: g, trip: @trip, cost: 0, balance: 0) }
    @trip.reprice_all!
  end

  def make_golfer(name, role)
    acct = Account.create!(first_name: name, email: "#{name.downcase}@ex.com", password: @pw)
    Golfer.create!(account: acct, club: @club, role: role)
  end

  def login(golfer)
    post login_path, params: { email: golfer.account.email, password: @pw }
  end

  test "the finances page settles the whole club and hides KPC-only framing" do
    @trip.expenses.create!(description: "House", amount: 300, golfer: @ada)
    @trip.settle!

    login(@owner)
    get club_finances_path(@club, trip_id: @trip.id)

    assert_response :success
    assert_select "h2", text: "Club-wide settlement"
    assert_select "h2", text: "Committee settlement", count: 0
    assert_no_match(/Man-nights/, response.body)
    # Everyone, the owner included, is in the breakdown (no ride-free on even_split).
    assert_match "Tony", response.body
    assert_match "Ada", response.body
    assert_match "Bo", response.body
  end

  test "the owner/committee appears in the unpaid list, not just default golfers" do
    login(@owner)
    get club_finances_path(@club, trip_id: @trip.id)

    assert_response :success
    assert_select "#gt-#{@owner.golfer_trips.find_by(trip: @trip).id}"
  end

  test "an expense can be credited to any participant, not just the committee" do
    login(@owner)
    get new_club_trip_expense_path(@club, @trip)

    assert_response :success
    # Ada is a default golfer; on a KPC trip she could not front an expense.
    assert_select "select#expense_golfer_id option", text: "Ada"
  end
end
