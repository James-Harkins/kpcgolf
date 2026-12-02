require "test_helper"

class ClubPickerTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @acct = Account.create!(first_name: "Multi", email: "multi@example.com", password: @pw)
    @club_a = Club.create!(name: "North Jersey")
    @club_b = Club.create!(name: "New York")
  end

  def login
    post login_path, params: { email: @acct.email, password: @pw }
  end

  test "an account in one club goes straight to its dashboard on sign in" do
    Golfer.create!(account: @acct, club: @club_a, role: :owner)
    login
    assert_redirected_to club_dashboard_path(@club_a)
  end

  test "an account in several clubs lands on the picker on sign in" do
    Golfer.create!(account: @acct, club: @club_a, role: :owner)
    Golfer.create!(account: @acct, club: @club_b, role: :default)
    login
    assert_redirected_to clubs_path
  end

  test "the picker lists every club the account belongs to" do
    Golfer.create!(account: @acct, club: @club_a, role: :owner)
    Golfer.create!(account: @acct, club: @club_b, role: :default)
    login
    get clubs_path
    assert_response :success
    assert_match "North Jersey", response.body
    assert_match "New York", response.body
  end

  test "the picker requires a signed-in account" do
    get clubs_path
    assert_redirected_to login_path
  end
end
