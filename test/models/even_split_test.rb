require "test_helper"

# The even_split ("commie") planning format: everyone owes an equal share, and the trip
# settles club-wide by who fronted the expenses. See Trip#even_split_share / #reprice_all! /
# #even_split_settlement and GolferTrip#reprice_even_split.
class EvenSplitTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @club = Club.create!(name: "Commie Crew")
    @trip = @club.trips.create!(name: "Split 2026", planning_format: :even_split,
                                even_split_basis: :budget, budget: 3000) # $3,000
  end

  def register(name, role: :default)
    acct = Account.create!(first_name: name, email: "#{name.downcase}@ex.com", password: "longenoughpass1")
    golfer = Golfer.create!(account: acct, club: @club, role: role)
    GolferTrip.create!(golfer: golfer, trip: @trip, cost: 0, balance: 0).tap(&:reprice!)
    golfer
  end

  test "the share is the budget divided by the headcount, rounded up" do
    assert_equal 0, @trip.even_split_share, "no share before anyone registers"
    register("Ada")
    register("Bo")
    register("Cy")
    assert_equal 1000, @trip.even_split_share
  end

  test "an uneven split rounds the share up to the cent so collections never fall short" do
    @trip.update!(budget: 1000) # $1,000
    3.times { |i| register("G#{i}") }
    assert_equal BigDecimal("333.34"), @trip.even_split_share, "ceil(1000 / 3) to the cent"
    assert_operator @trip.even_split_share * 3, :>=, 1000
  end

  test "everyone owes the share, committee included: no one rides free" do
    owner = register("Owner", role: :owner)
    admin = register("Admin", role: :admin)
    member = register("Member")
    @trip.reprice_all!
    [ owner, admin, member ].each do |golfer|
      gt = golfer.golfer_trips.find_by(trip: @trip)
      assert_equal 1000, gt.cost, "#{golfer.role} owes the equal share"
    end
  end

  test "reprice_all! recomputes every cost when the roster changes" do
    a = register("Ada")
    b = register("Bo")
    # Repricing one golfer doesn't ripple to the rest, so Ada is momentarily stale at the
    # old one-person share; reprice_all! is what brings the whole roster to the new share.
    assert_equal 3000, a.golfer_trips.find_by(trip: @trip).cost
    assert_equal 1500, b.golfer_trips.find_by(trip: @trip).cost

    @trip.reprice_all!
    assert_equal 1500, a.golfer_trips.find_by(trip: @trip).reload.cost, "ceil(3000 / 2)"
    assert_equal 1500, b.golfer_trips.find_by(trip: @trip).reload.cost
  end

  test "a manual adjustment rides on top of the share and survives repricing" do
    a = register("Ada")
    register("Bo")
    @trip.reprice_all!
    gt = a.golfer_trips.find_by(trip: @trip)
    assert gt.adjust_cost(adjustment: -200, note: "comped a round")
    assert_equal 1300, gt.cost # share 1500 - 200

    register("Cy")
    @trip.reprice_all!
    assert_equal 800, gt.reload.cost, "new share 1000 - 200 adjustment"
  end

  test "the live basis divides actual expenses instead of the budget" do
    @trip.update!(even_split_basis: :live, budget: nil)
    a = register("Ada")
    b = register("Bo")
    assert_equal 0, @trip.even_split_share, "no expenses yet"

    @trip.expenses.create!(golfer: a, description: "House", amount: 900)
    assert_equal 450, @trip.even_split_share # 900 / 2
    @trip.reprice_all!
    assert_equal 450, b.golfer_trips.find_by(trip: @trip).reload.cost
  end

  test "the club-wide settlement credits fronters and splits the rest equally" do
    tony = register("Tony", role: :owner)
    paulie = register("Paulie")
    chris = register("Chris")
    silvio = register("Silvio")
    @trip.reprice_all!

    @trip.expenses.create!(golfer: tony, description: "House", amount: 3000)
    @trip.expenses.create!(golfer: paulie, description: "Carts", amount: 600)

    balances = @trip.even_split_breakdown.to_h { |b| [ b[:golfer].display_name, b[:balance].round ] }
    assert_equal 2100, balances["Tony"]   # fronted 3000, share 900
    assert_equal(-300, balances["Paulie"]) # fronted 600, share 900
    assert_equal(-900, balances["Chris"])
    assert_equal(-900, balances["Silvio"])

    settlement = @trip.even_split_settlement
    assert settlement.all? { |s| s[:payee].display_name == "Tony" }, "everyone squares up with the fronter"
    assert_equal 2100, settlement.sum { |s| s[:amount] }, "transfers cover Tony's credit exactly"
  end

  test "the settlement nets to zero" do
    golfers = %w[A B C].map { |n| register(n) }
    @trip.reprice_all!
    @trip.expenses.create!(golfer: golfers[0], description: "Food", amount: 500)
    @trip.expenses.create!(golfer: golfers[1], description: "Beer", amount: 100)

    paid_out = @trip.even_split_settlement.sum { |s| s[:amount] }
    received = @trip.even_split_settlement.group_by { |s| s[:payee] }
                    .transform_values { |ss| ss.sum { |s| s[:amount] } }
    assert_equal paid_out, received.values.sum, "what debtors pay equals what creditors receive"
  end

  test "the club-wide settlement splits uneven expenses to the cent" do
    a, = %w[A B C].map { |n| register(n) }
    @trip.reprice_all!
    @trip.expenses.create!(golfer: a, description: "House", amount: BigDecimal("100.01"))

    breakdown = @trip.even_split_breakdown.to_h { |x| [ x[:golfer].display_name, x ] }
    assert_equal BigDecimal("33.34"), breakdown["A"][:fair_share].round(2), "100.01 / 3, rounded to the cent"

    settlement = @trip.even_split_settlement
    assert settlement.all? { |s| s[:payee].display_name == "A" }, "the others square up with the fronter"
    assert_equal BigDecimal("66.67"), settlement.sum { |s| s[:amount] }, "transfers reimburse A's rounded credit"
    assert settlement.any? { |s| s[:amount].frac.nonzero? }, "transfers carry cents, not whole dollars"
  end

  test "any registered golfer can front an even_split expense" do
    member = register("Rank", role: :default)
    expense = @trip.expenses.build(golfer: member, description: "Beer run", amount: 80)
    assert expense.valid?, expense.errors.full_messages.to_sentence
  end

  test "an unregistered golfer cannot front an even_split expense" do
    stranger_acct = Account.create!(first_name: "Stray", email: "stray@ex.com", password: "longenoughpass1")
    stranger = Golfer.create!(account: stranger_acct, club: @club, role: :default)
    expense = @trip.expenses.build(golfer: stranger, description: "Ghost", amount: 50)
    assert_not expense.valid?
    assert_includes expense.errors[:golfer], "must be registered for this trip"
  end

  test "deposits are enabled on budget basis and kpc, suppressed on live basis" do
    assert @trip.deposits_enabled?, "even_split budget keeps deposits"
    @trip.update!(even_split_basis: :live, budget: nil)
    assert_not @trip.deposits_enabled?, "even_split live suppresses deposits"
    kpc = @club.trips.create!(name: "KPC", planning_format: :kpc)
    assert kpc.deposits_enabled?
  end

  test "a live-basis signup never acquires a deposit acknowledgement" do
    @trip.update!(even_split_basis: :live, budget: nil, deposit_due_date: Date.new(2026, 5, 1))
    golfer = register("Rank")
    gt = golfer.golfer_trips.find_by(trip: @trip)
    assert_nil gt.deposit_policy_acknowledged_at, "no deposit ack when deposits are suppressed"
  end

  test "deposit reminders don't fire on a live-basis trip" do
    @trip.update!(even_split_basis: :live, budget: nil, starts_on: Date.new(2026, 6, 1),
                  deposit_due_date: Date.current + Trip.deposit_reminder_lead_days.days)
    register("Rank") # a default golfer who owes but can't have a deposit
    assert_no_enqueued_jobs { @trip.dispatch_deposit_reminders }
  end

  test "a KPC trip still restricts expense fronting to the committee" do
    kpc = @club.trips.create!(name: "KPC 2026", planning_format: :kpc)
    member_acct = Account.create!(first_name: "Reg", email: "reg@ex.com", password: "longenoughpass1")
    member = Golfer.create!(account: member_acct, club: @club, role: :default)
    GolferTrip.create!(golfer: member, trip: kpc, cost: 300, balance: 300)
    expense = kpc.expenses.build(golfer: member, description: "Nope", amount: 50)
    assert_not expense.valid?
    assert_includes expense.errors[:golfer], "must be a committee member of this club"
  end
end
