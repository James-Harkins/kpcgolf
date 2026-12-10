require "test_helper"

# Operational money is decimal(10,2) dollars, so figures carry cents and the derived amounts
# (deposits, fees) compute to the cent rather than the whole dollar. See the money migration.
class MoneyDecimalTest < ActiveSupport::TestCase
  setup do
    @club = Club.create!(name: "Pennywise GC")
    @trip = @club.trips.create!(name: "Cents 2026")
  end

  def register(name, cost: 0)
    acct = Account.create!(first_name: name, email: "#{name.downcase}@ex.com", password: "longenoughpass1")
    golfer = Golfer.create!(account: acct, club: @club, role: :default)
    GolferTrip.create!(golfer: golfer, trip: @trip, cost: cost, balance: cost)
  end

  test "a money column stores and reads back cents" do
    gt = register("Ada", cost: BigDecimal("150.75"))
    assert_equal BigDecimal("150.75"), gt.reload.cost
  end

  test "deposit_amount ceils to the cent" do
    assert_equal BigDecimal("50.01"), register("Bo", cost: BigDecimal("100.01")).deposit_amount
    assert_equal BigDecimal("90.50"), register("Cy", cost: 181).deposit_amount
  end

  test "a payment with cents records without truncation and balances to the cent" do
    gt = register("Di", cost: BigDecimal("200.50"))
    gt.payments.create!(amount: BigDecimal("75.25"))
    gt.recompute_balance!
    assert_equal BigDecimal("75.25"), gt.total_paid
    assert_equal BigDecimal("125.25"), gt.balance
  end

  test "adjust_cost carries cents onto the base cost" do
    gt = register("Ed", cost: 500)
    assert gt.adjust_cost(adjustment: "-12.50", note: "half a round")
    assert_equal BigDecimal("-12.50"), gt.cost_adjustment
    assert_equal BigDecimal("487.50"), gt.cost
  end

  test "card_fee_estimate is 2.9% plus 30c per charge, to the cent" do
    gt = register("Fi", cost: 1000)
    gt.payments.create!(amount: BigDecimal("1000"), stripe_checkout_session_id: "cs_test_fee")
    assert_equal BigDecimal("29.30"), @trip.card_fee_estimate # 1000 * 0.029 + 0.30
  end
end
