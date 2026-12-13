require "test_helper"

# A golfer's self-service account page: edit their own email/name (global identity) and this
# club's nickname. Email changes take effect immediately, validated for format and uniqueness.
class ProfilesTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "North Jersey")
    @owner = Golfer.create!(account: acct("tony"), club: @club, role: :owner)
    @me = Golfer.create!(account: acct("chris"), club: @club, role: :default, nickname: "Mooch")
  end

  def acct(local)
    Account.create!(first_name: local.capitalize, email: "#{local}@example.com", password: @pw)
  end

  def login(golfer)
    post login_path, params: { email: golfer.account.email, password: @pw }
  end

  test "a golfer can view their own account page" do
    login(@me)
    get club_account_path(@club)
    assert_response :success
    assert_select "input[name=?][value=?]", "account[email]", "chris@example.com"
    assert_select "input[name=?][value=?]", "golfer[nickname]", "Mooch"
  end

  test "a golfer updates their email, name, and nickname immediately" do
    login(@me)
    patch club_account_path(@club), params: {
      account: { first_name: "Christopher", last_name: "Moltisanti", email: "chrissy@example.com" },
      golfer: { nickname: "Chrissy" }
    }
    assert_redirected_to club_account_path(@club)
    @me.reload
    assert_equal "chrissy@example.com", @me.account.email
    assert_equal "Christopher", @me.account.first_name
    assert_equal "Chrissy", @me.nickname
  end

  test "the new email can be used to sign in" do
    login(@me)
    patch club_account_path(@club), params: { account: { first_name: "Chris", email: "chrissy@example.com" } }
    delete logout_path
    post login_path, params: { email: "chrissy@example.com", password: @pw }
    get club_dashboard_path(@club)
    assert_response :success
  end

  test "an email already taken by another account is rejected and nothing changes" do
    login(@me)
    patch club_account_path(@club), params: { account: { first_name: "Chris", email: "tony@example.com" } }
    assert_response :unprocessable_entity
    assert_equal "chris@example.com", @me.reload.account.email
  end

  test "a blank email is rejected" do
    login(@me)
    patch club_account_path(@club), params: { account: { first_name: "Chris", email: "" } }
    assert_response :unprocessable_entity
    assert_equal "chris@example.com", @me.reload.account.email
  end

  test "the account page is linked from the dashboard" do
    login(@me)
    get club_dashboard_path(@club)
    assert_select "a[href=?]", club_account_path(@club), text: "Account"
  end

  test "a logged-out visitor is sent to sign in" do
    get club_account_path(@club)
    assert_redirected_to login_path
  end
end
