require "test_helper"

# The operator broadcast compose form and its Stimulus wiring (asserted on the rendered markup,
# the project's convention for Stimulus features), plus the platform-menu link that reaches it.
class PlatformBroadcastUiTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @operator = Account.create!(first_name: "Op", email: "operator@kpc.golf", password: @pw)

    @club = Club.create!(name: "North Jersey")
    @tony = member("tony@example.com", :owner)
    @paulie = member("paulie@example.com", :admin)
    @chris = member("chris@example.com", :default)

    # A demo (reserved-domain) person who must not appear in the individual picker.
    @demo = Club.create!(name: "Demo Crew")
    @demo_owner = Account.create!(first_name: "Boss", email: "boss@dimeo.test", password: @pw)
    Golfer.create!(account: @demo_owner, club: @demo, role: :owner)

    post login_path, params: { email: @operator.email, password: @pw }
  end

  def member(email, role)
    acct = Account.create!(first_name: email.split("@").first.titleize, email: email, password: @pw)
    Golfer.create!(account: acct, club: @club, role: role)
    acct
  end

  test "the compose form carries the broadcast controller and audience dropdown" do
    get new_platform_broadcast_path
    assert_response :success
    assert_select "[data-controller='platform-broadcast']"
    assert_select "select[name=audience][data-platform-broadcast-target='audience'][data-action='platform-broadcast#audienceChanged']"
    assert_select "select[name=audience] option", 5
    %w[everyone owners admins club individual].each do |value|
      assert_select "select[name=audience] option[value=#{value}]"
    end
  end

  test "the everyone confirmation and the per-club picker are present as conditional blocks" do
    get new_platform_broadcast_path
    assert_select "[data-platform-broadcast-target='everyoneBlock'] input[type=checkbox][name=confirm_everyone]"
    assert_select "[data-platform-broadcast-target='clubBlock'] select[name=club_id]"
  end

  test "the individual picker lists only real people with select-all and a running count" do
    get new_platform_broadcast_path
    assert_select "[data-platform-broadcast-target='individualBlock']"
    assert_select "input[data-platform-broadcast-target='selectAll'][data-action='platform-broadcast#toggleAll']"
    assert_select "[data-platform-broadcast-target='count']", text: "0 of 3 selected"
    assert_select "input[type=checkbox][name='individual_ids[]'][data-platform-broadcast-target='person']", 3
    assert_select "input[name='individual_ids[]'][value=?]", @demo_owner.id.to_s, count: 0
  end

  test "the operator overview links to the broadcast form" do
    get platform_root_path
    assert_response :success
    assert_select "a[href=?]", new_platform_broadcast_path, text: "Broadcast"
  end
end
