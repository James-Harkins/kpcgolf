require "test_helper"

class ClubSettingsTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "Club A")
    @owner_acct = Account.create!(first_name: "Owner", email: "owner@example.com", password: @pw)
    @owner = Golfer.create!(account: @owner_acct, club: @club, role: :owner)
    @admin_acct = Account.create!(first_name: "Admin", email: "admin@example.com", password: @pw)
    @admin = Golfer.create!(account: @admin_acct, club: @club, role: :admin)
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "the owner views and updates the treasurer fields" do
    login(@owner_acct)
    get club_settings_path(@club)
    assert_response :success

    patch club_settings_path(@club), params: { club: {
      treasurer_id: @admin.id, treasurer_venmo: "@paulie", treasurer_paypal: "paypal.me/paulie"
    } }
    assert_redirected_to club_settings_path(@club)
    @club.reload
    assert_equal @admin, @club.treasurer
    assert_equal "@paulie", @club.treasurer_venmo
  end

  test "the treasurer must be an admin of this club" do
    login(@owner_acct)
    outsider = Golfer.create!(account: Account.create!(first_name: "Out", email: "out@example.com", password: @pw),
                              club: Club.create!(name: "Other"), role: :owner)
    patch club_settings_path(@club), params: { club: { treasurer_id: outsider.id } }
    assert_nil @club.reload.treasurer
  end

  test "settings update cannot mass-assign slug or invite_token" do
    login(@owner_acct)
    original_slug = @club.slug
    original_token = @club.invite_token

    patch club_settings_path(@club), params: { club: {
      treasurer_venmo: "@paulie", slug: "hijacked", invite_token: "hijacked"
    } }

    @club.reload
    assert_equal original_slug, @club.slug
    assert_equal original_token, @club.invite_token
  end

  test "regenerating the invite rotates the token" do
    login(@owner_acct)
    original_token = @club.invite_token

    post club_regenerate_invite_path(@club)
    assert_redirected_to club_settings_path(@club)
    assert_not_equal original_token, @club.reload.invite_token
  end

  test "a non-owner admin cannot reach settings" do
    login(@admin_acct)
    get club_settings_path(@club)
    assert_redirected_to club_dashboard_path(@club)

    patch club_settings_path(@club), params: { club: { treasurer_name: "Nope" } }
    assert_redirected_to club_dashboard_path(@club)
    assert_nil @club.reload.treasurer_name
  end
end
