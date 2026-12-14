require "test_helper"

# Covers the per-trip reminder fan-out that emails.rake drives across every club.
class ReminderDispatchTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @club = Club.create!(name: "North Jersey")
    @owner = make_golfer("tony", :owner)
    @unpaid = make_golfer("chris", :default)
    @paid = make_golfer("paulie", :default)

    @trip = @club.trips.create!(name: "Myrtle 2026", starts_on: Date.new(2026, 6, 1))
    @trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)

    GolferTrip.create!(golfer: @owner, trip: @trip, cost: 0, balance: 0, is_paid: true)
    GolferTrip.create!(golfer: @unpaid, trip: @trip, cost: 200, balance: 200)
    paid_gt = GolferTrip.create!(golfer: @paid, trip: @trip, cost: 200, balance: 200)
    paid_gt.payments.create!(amount: 200)
    paid_gt.recompute_balance!
  end

  def make_golfer(handle, role)
    Golfer.create!(account: Account.create!(first_name: handle.capitalize, email: "#{handle}@nj.test", password: "longenoughpass1"),
                   club: @club, role: role)
  end

  def jobs_for(method)
    enqueued_jobs.select { |j| j[:args].first == method }
  end

  def recipients_for(method)
    jobs_for(method).flat_map { |j| j[:args][1] }
  end

  # --- Pre-trip reminders (one month out) ---

  test "one month out enqueues paid and unpaid reminders split by balance" do
    @trip.dispatch_trip_reminders(today: Date.new(2026, 5, 1))
    assert_equal [ @unpaid.id ], recipients_for("trip_reminder_unpaid")
    assert_equal [ @owner.id, @paid.id ].sort, recipients_for("trip_reminder_paid").sort
  end

  test "trip reminders no-op on an off date" do
    assert_no_enqueued_jobs { @trip.dispatch_trip_reminders(today: Date.new(2026, 5, 15)) }
  end

  test "one week out sends the final notice to unpaid balances only" do
    @trip.dispatch_trip_reminders(today: Date.new(2026, 5, 25))
    assert_equal [ @unpaid.id ], recipients_for("balance_final_notice")
    assert_empty jobs_for("trip_reminder_paid")
  end

  # --- Deposit reminders ---

  test "the first staged deposit reminder hits only default golfers who haven't met it" do
    @trip.update!(deposit_due_date: Date.new(2026, 5, 1))
    @trip.dispatch_deposit_reminders(today: Date.new(2026, 4, 14)) # stage 1: 17 days out
    # @paid met the deposit (balance 0), @unpaid has not; @owner is committee, excluded.
    assert_equal [ @unpaid.id ], recipients_for("deposit_reminder")
    assert_equal 1, jobs_for("deposit_reminder").first[:args].last # stage passed through
  end

  test "staged deposit reminders fire at each lead before the deadline" do
    @trip.update!(deposit_due_date: Date.new(2026, 5, 1))

    @trip.dispatch_deposit_reminders(today: Date.new(2026, 4, 21)) # 10 days out: stage 2
    assert_equal [ @unpaid.id ], recipients_for("deposit_reminder")
    assert_equal 2, jobs_for("deposit_reminder").first[:args].last

    @trip.dispatch_deposit_reminders(today: Date.new(2026, 4, 30)) # 1 day out: stage 3
    assert_equal 3, jobs_for("deposit_reminder").last[:args].last
  end

  test "deposit reminders stay silent on an off-schedule day" do
    @trip.update!(deposit_due_date: Date.new(2026, 5, 1))
    assert_no_enqueued_jobs { @trip.dispatch_deposit_reminders(today: Date.new(2026, 4, 20)) }
  end

  test "deposit final call fires on the deadline day" do
    @trip.update!(deposit_due_date: Date.new(2026, 5, 1))
    @trip.dispatch_deposit_reminders(today: Date.new(2026, 5, 1))
    assert_equal [ @unpaid.id ], recipients_for("deposit_final_call")
  end

  test "deposit reminders no-op without a deposit due date" do
    assert_no_enqueued_jobs { @trip.dispatch_deposit_reminders(today: Date.new(2026, 5, 1)) }
  end

  # --- Bed availability ---

  test "bed availability emails unregistered golfers and reports to the committee, excluding opt-outs" do
    @trip.update!(starts_on: Date.current + 30)
    bedroom = @trip.houses.create!(name: "Main").bedrooms.create!(name: "Room 1")
    bedroom.beds.create!(capacity: 2, rank: 1)
    unregistered = make_golfer("bobby", :default)
    opted_out = make_golfer("sil", :default)
    BedAlertOptOut.create!(golfer: opted_out, trip: @trip)

    @trip.dispatch_bed_availability

    assert_equal [ unregistered.id ], recipients_for("bed_availability")
    assert_equal [ @owner.id ], recipients_for("bed_count_report")
  end

  test "bed availability no-ops when no beds are entered" do
    @trip.update!(starts_on: Date.current + 30)
    assert_no_enqueued_jobs { @trip.dispatch_bed_availability }
  end

  test "bed availability no-ops once the trip has started" do
    @trip.houses.create!(name: "Main").bedrooms.create!(name: "Room 1").beds.create!(capacity: 2, rank: 1)
    @trip.update!(starts_on: Date.current - 1)
    assert_no_enqueued_jobs { @trip.dispatch_bed_availability }
  end

  test "bed availability stops once the deposit deadline has passed" do
    @trip.houses.create!(name: "Main").bedrooms.create!(name: "Room 1").beds.create!(capacity: 2, rank: 1)
    make_golfer("bobby", :default) # an unregistered golfer who would otherwise be nudged
    @trip.update!(starts_on: Date.current + 30, deposit_due_date: Date.current - 1)
    assert_no_enqueued_jobs { @trip.dispatch_bed_availability }
  end

  # --- Paywall: the email_automation per-trip unlock ---

  def with_monetization
    ENV["MONETIZATION_ENABLED"] = "true"
    yield
  ensure
    ENV.delete("MONETIZATION_ENABLED")
  end

  test "with monetization on the reminder fan-out no-ops for a trip without the unlock" do
    with_monetization do
      assert_no_enqueued_jobs { @trip.dispatch_trip_reminders(today: Date.new(2026, 5, 1)) }
      assert_no_enqueued_jobs do
        @trip.update!(deposit_due_date: Date.new(2026, 5, 1))
        @trip.dispatch_deposit_reminders(today: Date.new(2026, 5, 1))
      end
    end
  end

  test "with monetization on the email_automation unlock turns the fan-out back on" do
    with_monetization do
      @trip.trip_unlocks.create!(feature: "email_automation")
      @trip.dispatch_trip_reminders(today: Date.new(2026, 5, 1))
      assert_equal [ @unpaid.id ], recipients_for("trip_reminder_unpaid")
    end
  end

  # --- Tenant isolation ---

  test "another club's golfers never appear in the fan-out" do
    other_club = Club.create!(name: "New York")
    other_owner = Golfer.create!(account: Account.create!(first_name: "Carmine", email: "carmine@ny.test", password: "longenoughpass1"), club: other_club, role: :owner)
    other_trip = other_club.trips.create!(name: "Hamptons 2026", starts_on: Date.new(2026, 6, 1))
    other_trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    GolferTrip.create!(golfer: other_owner, trip: other_trip, cost: 200, balance: 200)

    @trip.dispatch_trip_reminders(today: Date.new(2026, 5, 1))
    all_recipients = enqueued_jobs.flat_map { |j| j[:args][1] }
    assert_not_includes all_recipients, other_owner.id
  end
end
