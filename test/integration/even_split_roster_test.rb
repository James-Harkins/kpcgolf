require "test_helper"

# On an even_split trip the share depends on the headcount, so a signup or a reservation
# deletion has to reprice the whole roster, not just the one golfer. (KPC/manual trips price
# per golfer, so they must stay untouched.)
class EvenSplitRosterTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "Commie Crew")
    @owner = Golfer.create!(account: Account.create!(first_name: "O", email: "o@ex.com", password: @pw),
                            club: @club, role: :owner)
    @trip = @club.trips.create!(name: "Split", planning_format: :even_split,
                                even_split_basis: :budget, budget_cents: 300_000)
    @trip.activate!
    @trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    @trip.rounds.create!(plays_on: Date.new(2026, 6, 1), cost: 120)
  end

  def make_member(name)
    acct = Account.create!(first_name: name, email: "#{name.downcase}@ex.com", password: @pw)
    Golfer.create!(account: acct, club: @club, role: :default)
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "a new signup reprices the whole roster down to the new share" do
    ada = make_member("Ada")
    GolferTrip.create!(golfer: ada, trip: @trip, cost: 0, balance: 0).reprice!
    assert_equal 3000, ada.golfer_trips.find_by(trip: @trip).cost, "one golfer owes the whole budget"

    bo = make_member("Bo")
    login(bo.account)
    post club_trip_register_path(@club, @trip), params: { full_trip: "1" }

    assert_equal 1500, ada.golfer_trips.find_by(trip: @trip).reload.cost, "Ada reprices when Bo joins"
    assert_equal 1500, bo.golfer_trips.find_by(trip: @trip).cost
  end

  test "deleting a reservation reprices the remaining roster up" do
    ada = make_member("Ada")
    bo = make_member("Bo")
    ada_gt = GolferTrip.create!(golfer: ada, trip: @trip, cost: 0, balance: 0)
    bo_gt = GolferTrip.create!(golfer: bo, trip: @trip, cost: 0, balance: 0)
    @trip.reprice_all!
    assert_equal 1500, ada_gt.reload.cost

    login(@owner.account)
    delete club_golfer_trip_path(@club, bo_gt)

    assert_equal 3000, ada_gt.reload.cost, "Ada absorbs the whole budget once Bo is gone"
    assert_not GolferTrip.exists?(bo_gt.id)
  end
end
