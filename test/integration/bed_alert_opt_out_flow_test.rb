require "test_helper"

class BedAlertOptOutFlowTest < ActionDispatch::IntegrationTest
  setup do
    @club = Club.create!(name: "North Jersey")
    @golfer = Golfer.create!(account: Account.create!(first_name: "Chris", email: "chris@nj.test", password: "longenoughpass1"), club: @club, role: :default)
    @trip = @club.trips.create!(name: "Myrtle 2026")
    @token = BedAlertOptOut.token_for(@golfer, @trip)
  end

  test "GET confirms the opt-out without creating a record" do
    assert_no_difference "BedAlertOptOut.count" do
      get bed_alert_opt_out_path(token: @token)
    end
    assert_response :success
    assert_select "h1", /Stop bed-availability emails/
  end

  test "POST records the opt-out" do
    assert_difference "BedAlertOptOut.count", 1 do
      post bed_alert_opt_out_path(token: @token)
    end
    assert_response :success
    assert BedAlertOptOut.exists?(golfer: @golfer, trip: @trip)
  end

  test "POST twice is idempotent" do
    post bed_alert_opt_out_path(token: @token)
    assert_no_difference "BedAlertOptOut.count" do
      post bed_alert_opt_out_path(token: @token)
    end
  end

  test "an invalid token is a 404 and records nothing" do
    assert_no_difference "BedAlertOptOut.count" do
      get bed_alert_opt_out_path(token: "garbage")
    end
    assert_response :not_found
  end
end
