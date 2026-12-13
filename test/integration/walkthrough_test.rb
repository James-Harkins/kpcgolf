require "test_helper"

class WalkthroughTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "North Jersey")
    @owner = golfer("owner", :owner)
    @admin = golfer("admin", :admin)
    @member = golfer("member", :default)
  end

  def golfer(local, role)
    Golfer.create!(account: Account.create!(first_name: local.capitalize, email: "#{local}@example.com", password: @pw),
                   club: @club, role: role)
  end

  def login(golfer)
    post login_path, params: { email: golfer.account.email, password: @pw }
  end

  test "each role gets its own walkthrough, auto-opening on a first visit" do
    login(@owner)
    get club_dashboard_path(@club)
    assert_select "[data-controller='walkthrough'][data-walkthrough-auto-value='true']"
    assert_select "[data-walkthrough-target='slide']", 5
    assert_match "You run North Jersey", response.body

    login(@admin)
    get club_dashboard_path(@club)
    assert_select "[data-walkthrough-target='slide']", 4
    assert_match "on the committee for North Jersey", response.body

    login(@member)
    get club_dashboard_path(@club)
    assert_select "[data-walkthrough-target='slide']", 3
    assert_match "how the trip works", response.body
  end

  test "the dashboard no longer carries a Show me around button; replay lives on the account page" do
    login(@member)
    get club_dashboard_path(@club)
    assert_select "button[data-action='walkthrough#open']", 0
    assert_select "a[href=?]", club_account_path(@club), text: "Account"
    assert_select "button[data-action='walkthrough#close']", text: "Skip the tour"
  end

  test "the account page replays the tour by reopening it on the dashboard" do
    login(@member)
    get club_account_path(@club)
    assert_select "a[href=?]", club_dashboard_path(@club, tour: "1"), text: /Replay the tour/
  end

  test "the dashboard force-opens the tour when reached with ?tour, even once seen" do
    login(@member)
    @member.mark_walkthrough_seen!
    get club_dashboard_path(@club, tour: "1")
    assert_select "[data-controller='walkthrough'][data-walkthrough-auto-value='true']"
  end

  test "dismissing marks it seen so it no longer auto-opens" do
    login(@member)
    post club_walkthrough_dismiss_path(@club)
    assert_response :no_content
    assert_not @member.reload.walkthrough_pending?

    get club_dashboard_path(@club)
    assert_select "[data-controller='walkthrough'][data-walkthrough-auto-value='false']"
  end
end
