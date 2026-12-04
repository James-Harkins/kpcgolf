require "test_helper"

class ExpenseSettlementTest < ActiveSupport::TestCase
  setup do
    @club = Club.create!(name: "C")
    @owner = make_golfer("owner", :owner)
    @a = make_golfer("a", :admin)
    @b = make_golfer("b", :admin)
    @club.update!(treasurer: @owner)

    @trip = @club.trips.create!(name: "T")
    # Two default golfers, $300 each => $600 projected revenue.
    2.times { |i| GolferTrip.create!(golfer: make_golfer("g#{i}", :default), trip: @trip, cost: 300) }

    # Expenses: owner $900, admin A $300 => $1200 total.
    @trip.expenses.create!(golfer: @owner, description: "House", amount: 900)
    @trip.expenses.create!(golfer: @a, description: "Carts", amount: 300)
  end

  test "an expense payer must be a committee member of this club" do
    default = make_golfer("plain", :default)
    expense = @trip.expenses.build(golfer: default, description: "x", amount: 50)
    assert_not expense.valid?
  end

  test "total_expenses and net deficit" do
    assert_equal 1200, @trip.total_expenses
    assert_equal 600, @trip.admin_net_deficit # 1200 expenses - 600 revenue
  end

  test "breakdown offsets the treasurer by collected revenue and splits the share" do
    by_name = @trip.admin_cost_breakdown.index_by { |b| b[:golfer] }
    # share = 600 / 3 = 200. Treasurer paid = 900 - 600 = 300 => owed 100.
    assert_in_delta 100, by_name[@owner][:balance], 0.01
    assert_in_delta 100, by_name[@a][:balance], 0.01   # paid 300 - 200 share
    assert_in_delta(-200, by_name[@b][:balance], 0.01) # paid 0 - 200 share
    assert by_name[@owner][:is_treasurer]
  end

  test "settlements move money from debtor to creditors and net to zero" do
    settlements = @trip.admin_settlements
    assert settlements.all? { |s| s[:payer] == @b }
    assert_equal 200, settlements.sum { |s| s[:amount] }
    assert_equal [ @a, @owner ].to_set, settlements.map { |s| s[:payee] }.to_set
  end

  test "settlement falls back to the club treasurer when the trip has none" do
    assert_nil @trip.treasurer
    assert_equal @owner, @trip.settlement_treasurer
  end

  test "a trip's own treasurer overrides the club treasurer in the settlement" do
    @trip.update!(treasurer: @a)

    assert_equal @a, @trip.settlement_treasurer
    by = @trip.admin_cost_breakdown.index_by { |b| b[:golfer] }
    assert by[@a][:is_treasurer]
    assert_not by[@owner][:is_treasurer]
    # A is now credited with the $600 collected: 300 expenses - 600 revenue = -300.
    assert_in_delta(-300, by[@a][:paid], 0.01)
  end

  test "a trip treasurer must be a committee member of this club" do
    @trip.treasurer = make_golfer("plain2", :default)

    assert_not @trip.valid?
    assert_includes @trip.errors[:treasurer], "must be an admin of this club"
  end

  private

  def make_golfer(local, role)
    acct = Account.create!(first_name: local, email: "#{local}@example.com", password: "longenoughpass1")
    Golfer.create!(account: acct, club: @club, role: role, nickname: local)
  end
end
