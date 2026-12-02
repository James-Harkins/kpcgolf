require "test_helper"

class BedCapacityAlertTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "North Jersey")
    @owner = Golfer.create!(account: Account.create!(first_name: "Tony", email: "tony@nj.test", password: @pw), club: @club, role: :owner)
    @member = Golfer.create!(account: Account.create!(first_name: "Chris", email: "chris@nj.test", password: @pw), club: @club, role: :default)

    @trip = @club.trips.create!(name: "Myrtle 2026")
    @night = @trip.nights.create!(stay_on: Date.new(2026, 6, 1), cost: 100)
    @trip.activate!

    # One capacity-1 bed: the next signup for that night zeroes full-week beds.
    @trip.houses.create!(name: "Main").bedrooms.create!(name: "Room 1").beds.create!(capacity: 1, rank: 1)
  end

  test "a signup that zeroes full-week beds alerts the committee" do
    post login_path, params: { email: @member.account.email, password: @pw }

    assert_enqueued_with(job: BulkMailJob, args: [ "bed_capacity_reached", [ @owner.id ], @trip ]) do
      post club_trip_register_path(@club, @trip), params: { nights: [ @night.id ] }
    end
  end

  test "no capacity alert while full-week beds remain" do
    @trip.houses.first.bedrooms.first.beds.create!(capacity: 1, rank: 2)
    post login_path, params: { email: @member.account.email, password: @pw }

    post club_trip_register_path(@club, @trip), params: { nights: [ @night.id ] }
    assert_empty enqueued_jobs.select { |j| j[:args].first == "bed_capacity_reached" }
  end
end
