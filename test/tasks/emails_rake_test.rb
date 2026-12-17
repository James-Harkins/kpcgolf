require "test_helper"
require "rake"

# The reminder rake tasks run in a short-lived process, so they must deliver mail
# inline rather than leaving it on the async queue (which never drains before exit).
class EmailsRakeTest < ActiveSupport::TestCase
  setup do
    Kpcgolf::Application.load_tasks if Rake::Task.tasks.empty?
    @original_adapter = ActiveJob::Base.queue_adapter
    ActionMailer::Base.deliveries.clear

    @club = Club.create!(name: "North Jersey")
    @owner = make_golfer("tony", :owner)
    @unpaid = make_golfer("chris", :default)

    @trip = @club.trips.create!(name: "Myrtle 2026", starts_on: Date.new(2026, 6, 1))
    @trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    @trip.activate!
    GolferTrip.create!(golfer: @owner, trip: @trip, cost: 0, balance: 0, is_paid: true)
    GolferTrip.create!(golfer: @unpaid, trip: @trip, cost: 200, balance: 200)
  end

  teardown do
    ActiveJob::Base.queue_adapter = @original_adapter
    ActionMailer::Base.deliveries.clear
    Rake::Task["emails:send_reminders"].reenable
  end

  def make_golfer(handle, role)
    Golfer.create!(account: Account.create!(first_name: handle.capitalize, email: "#{handle}@nj.test", password: "longenoughpass1"),
                   club: @club, role: role)
  end

  test "send_reminders delivers the one-month reminder inline, not merely enqueued" do
    # One month out, only the paid-up golfer (@owner) gets the friendly reminder; the unpaid
    # golfer is handled by the balance cadence, which is idle here (no final payment due date).
    travel_to Date.new(2026, 5, 1) do
      assert_difference -> { ActionMailer::Base.deliveries.size }, 1 do
        Rake::Task["emails:send_reminders"].invoke
      end
    end
  end
end
