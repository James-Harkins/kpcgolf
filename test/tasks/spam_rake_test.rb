require "test_helper"
require "rake"

class SpamRakeTest < ActiveSupport::TestCase
  setup do
    Kpcgolf::Application.load_tasks if Rake::Task.tasks.empty?
    @task = Rake::Task["spam:remove_club"]
    @task.reenable
  end

  def owner_account(email)
    Account.create!(first_name: "X", email: email, password: "longenoughpass1")
  end

  test "remove_club deletes a trip-less club and its orphaned owner account" do
    club = Club.create!(name: "Spammy")
    account = owner_account("spam@dimeo.test")
    Golfer.create!(account: account, club: club, role: :owner)

    assert_difference [ "Club.count", "Account.count", "Golfer.count" ], -1 do
      capture_io { @task.invoke(club.slug) }
    end
    assert_nil Club.find_by(slug: club.slug)
    assert_nil Account.find_by(email: "spam@dimeo.test")
  end

  test "remove_club refuses a club that has trips" do
    club = Club.create!(name: "Real")
    Golfer.create!(account: owner_account("real@example.com"), club: club, role: :owner)
    club.trips.create!(name: "A Trip")

    assert_no_difference "Club.count" do
      assert_raises(SystemExit) { capture_io { @task.invoke(club.slug) } }
    end
  end
end
