require "test_helper"

# The non-negotiable: no club can ever reach another club's data.
class TenantIsolationTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @a = Account.create!(first_name: "A", email: "a@example.com", password: @pw)
    @b = Account.create!(first_name: "B", email: "b@example.com", password: @pw)
    @club_a = Club.create!(name: "Club A")
    @club_b = Club.create!(name: "Club B")
    Golfer.create!(account: @a, club: @club_a, role: :owner)
    Golfer.create!(account: @b, club: @club_b, role: :owner)
  end

  def login(account)
    post login_path, params: { email: account.email, password: @pw }
  end

  test "member can view their own club dashboard" do
    login(@a)
    get club_dashboard_path(@club_a)
    assert_response :success
    assert_select "h1", text: @club_a.name
  end

  test "a logged-in non-member gets 404 for another club, with no leak" do
    login(@a)
    get club_dashboard_path(@club_b)
    assert_response :not_found
  end

  test "anonymous user is redirected to login, not shown the club" do
    get club_dashboard_path(@club_a)
    assert_redirected_to login_path
  end

  test "unknown club slug is 404" do
    login(@a)
    get "/c/does-not-exist/dashboard"
    assert_response :not_found
  end
end
