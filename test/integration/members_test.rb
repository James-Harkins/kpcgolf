require "test_helper"

class MembersTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "Club A")
    @owner_acct = Account.create!(first_name: "Owner", email: "owner@example.com", password: @pw)
    @owner = Golfer.create!(account: @owner_acct, club: @club, role: :owner)
    @admin_acct = Account.create!(first_name: "Admin", email: "admin@example.com", password: @pw)
    @admin = Golfer.create!(account: @admin_acct, club: @club, role: :admin)
    @member_acct = Account.create!(first_name: "Member", email: "member@example.com", password: @pw)
    @member = Golfer.create!(account: @member_acct, club: @club, role: :default)
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "the owner lists members" do
    login(@owner_acct)
    get club_members_path(@club)
    assert_response :success
  end

  test "the roster shows a treasurer badge in addition to the admin role" do
    @club.update!(treasurer: @admin)
    login(@owner_acct)
    get club_members_path(@club)
    assert_select ".badge", text: "treasurer"
    assert_select ".badge", text: "admin"
  end

  test "the owner promotes a default golfer to admin and back" do
    login(@owner_acct)
    patch role_club_member_path(@club, @member), params: { role: "admin" }
    assert @member.reload.admin?

    patch role_club_member_path(@club, @member), params: { role: "default" }
    assert @member.reload.default?
  end

  test "ownership transfer swaps roles atomically and keeps one owner" do
    login(@owner_acct)
    patch role_club_member_path(@club, @admin), params: { role: "owner" }
    assert_redirected_to club_dashboard_path(@club)
    assert @admin.reload.owner?
    assert @owner.reload.admin?
    assert_equal 1, @club.golfers.where(role: :owner).count
  end

  test "the owner cannot change their own role" do
    login(@owner_acct)
    patch role_club_member_path(@club, @owner), params: { role: "admin" }
    assert @owner.reload.owner?
  end

  test "a plain role change cannot demote the owner" do
    login(@owner_acct)
    patch role_club_member_path(@club, @owner), params: { role: "default" }
    assert @owner.reload.owner?
  end

  test "the owner revokes a membership" do
    login(@owner_acct)
    assert_difference "@club.golfers.count", -1 do
      delete club_member_path(@club, @member)
    end
  end

  test "the owner cannot remove themselves" do
    login(@owner_acct)
    assert_no_difference "@club.golfers.count" do
      delete club_member_path(@club, @owner)
    end
    assert @owner.reload.owner?
  end

  test "a non-owner admin can view the roster but not manage it" do
    login(@admin_acct)
    get club_members_path(@club)
    assert_response :success
    assert_select "a", text: "Add golfer", count: 0 # management controls are owner-only
    assert_select "form[action=?]", role_club_member_path(@club, @member), count: 0

    patch role_club_member_path(@club, @member), params: { role: "admin" }
    assert_redirected_to club_dashboard_path(@club)
    assert @member.reload.default?
  end

  test "another club's owner cannot reach this club's members" do
    other_club = Club.create!(name: "Club B")
    other_acct = Account.create!(first_name: "Other", email: "other@example.com", password: @pw)
    Golfer.create!(account: other_acct, club: other_club, role: :owner)

    login(other_acct)
    get club_members_path(@club)
    assert_response :not_found

    patch role_club_member_path(@club, @member), params: { role: "admin" }
    assert_response :not_found
    assert @member.reload.default?
  end

  test "the owner adds a golfer by hand and a welcome email goes out" do
    login(@owner_acct)
    assert_difference [ "Account.count", "Golfer.count" ], 1 do
      assert_enqueued_email_with GolferMailer, :welcome, args: ->(a) { a[0].email == "new@example.com" } do
        post club_members_path(@club), params: { account: { first_name: "New Guy", email: "new@example.com" }, member: { nickname: "Newbie" } }
      end
    end
    golfer = @club.golfers.find_by(nickname: "Newbie")
    assert golfer.default?
    assert_equal "New Guy", golfer.account.name
  end

  test "adding an existing account just grants membership, no welcome email" do
    existing = Account.create!(first_name: "Existing", email: "existing@example.com", password: @pw)
    login(@owner_acct)
    assert_no_enqueued_emails do
      assert_difference "Golfer.count", 1 do
        post club_members_path(@club), params: { account: { first_name: "x", email: "existing@example.com" } }
      end
    end
    assert @club.golfers.exists?(account: existing)
  end

  test "the owner edits a golfer's profile" do
    login(@owner_acct)
    patch club_member_path(@club, @member),
          params: { account: { first_name: "Renamed", email: "renamed@example.com" }, member: { nickname: "Nick" } }
    @member.reload
    assert_equal "Renamed", @member.account.name
    assert_equal "renamed@example.com", @member.email
    assert_equal "Nick", @member.nickname
  end
end
