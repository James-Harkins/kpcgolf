require "test_helper"

class MembershipTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "Club A")
    owner = Account.create!(first_name: "Owner", email: "owner@example.com", password: @pw)
    Golfer.create!(account: owner, club: @club, role: :owner)
    @token = @club.invite_token
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "a stranger joins the club via a valid invite link and is asked to confirm" do
    assert_difference [ "Account.count", "Golfer.count" ], 1 do
      post club_join_path(@club), params: {
        token: @token, nickname: "Tiger",
        account: { first_name: "New Guy", email: "new@example.com", password: @pw, password_confirmation: @pw }
      }
    end
    golfer = @club.golfers.find_by(nickname: "Tiger")
    assert golfer.default?
    assert_equal "new@example.com", golfer.account.email
    assert_not golfer.account.confirmed?, "a new signup is unconfirmed until it clicks the link"
    assert_redirected_to login_path
  end

  test "a bad token creates nothing" do
    assert_no_difference [ "Account.count", "Golfer.count" ] do
      post club_join_path(@club), params: {
        token: "wrong",
        account: { first_name: "New Guy", email: "new@example.com", password: @pw, password_confirmation: @pw }
      }
    end
    assert_response :unprocessable_entity
  end

  test "another club's token does not grant membership" do
    other = Club.create!(name: "Club B")
    assert_no_difference "Golfer.count" do
      post club_join_path(@club), params: {
        token: other.invite_token,
        account: { first_name: "X", email: "x@example.com", password: @pw, password_confirmation: @pw }
      }
    end
    assert_response :unprocessable_entity
  end

  test "a logged-in account joins with one click and isn't duplicated" do
    acct = Account.create!(first_name: "Member", email: "m@example.com", password: @pw)
    login(acct)

    assert_difference "@club.golfers.count", 1 do
      post club_join_path(@club), params: { token: @token }
    end
    assert_no_difference "Golfer.count" do
      post club_join_path(@club), params: { token: @token }
    end
    assert_redirected_to club_dashboard_path(@club)
  end

  test "a new account joining must confirm its email before getting in" do
    post club_join_path(@club), params: {
      token: @token,
      account: { first_name: "Golfer", email: "g@example.com", password: @pw, password_confirmation: @pw }
    }
    assert_redirected_to login_path
    assert_not Account.find_by(email: "g@example.com").confirmed?
  end

  test "the join page 404s on an unknown club slug" do
    get "/c/no-such-club/join", params: { token: "x" }
    assert_response :not_found
  end
end
