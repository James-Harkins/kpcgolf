require "test_helper"

# The per-trip paywall moat: enforcement, the upsell, locked UI, and the comp path. Every
# test that turns monetization on restores it in an ensure block so workers stay isolated.
class PaywallTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "North Jersey")
    @owner_acct = Account.create!(first_name: "Tony", email: "tony@dimeo.test", password: @pw)
    @owner = Golfer.create!(account: @owner_acct, club: @club, role: :owner)
    @admin_acct = Account.create!(first_name: "Paulie", email: "paulie@dimeo.test", password: @pw)
    @admin = Golfer.create!(account: @admin_acct, club: @club, role: :admin)
    @member_acct = Account.create!(first_name: "Chris", email: "chris@dimeo.test", password: @pw)
    @member = Golfer.create!(account: @member_acct, club: @club, role: :default)
    # The platform operator (test env PLATFORM_ADMIN_EMAILS = operator@kpc.golf), also a club
    # admin so they can reach the club-scoped upsell. Only they may comp.
    @operator_acct = Account.create!(first_name: "Op", email: "operator@kpc.golf", password: @pw)
    @operator = Golfer.create!(account: @operator_acct, club: @club, role: :admin)

    @trip = @club.trips.create!(name: "Scottsdale 2027", starts_on: Date.current + 60)
    @trip.nights.create!(stay_on: Date.current + 60, cost: 150)
    @trip.activate!
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  def with_monetization
    ENV["MONETIZATION_ENABLED"] = "true"
    yield
  ensure
    ENV.delete("MONETIZATION_ENABLED")
  end

  # --- Off (default): everything free, UI unchanged ---

  test "with monetization off every gated feature is reachable" do
    login(@owner_acct)
    get club_trip_bed_assignments_path(@club, @trip)
    assert_response :success
    get club_trip_tournament_path(@club, @trip)
    assert_response :success
  end

  test "with monetization off the dashboard shows plain feature links, no lock glyph" do
    login(@admin_acct)
    get club_dashboard_path(@club)
    assert_response :success
    assert_select "a[href=?]", club_trip_bed_assignments_path(@club, @trip)
    assert_select "a[href=?]", club_trip_tournament_path(@club, @trip)
    assert_not_includes response.body, "🔒"
  end

  # --- On: a locked feature shows the upsell, not the feature ---

  test "with monetization on a locked feature redirects to its upsell page" do
    with_monetization do
      login(@admin_acct)
      get club_trip_bed_assignments_path(@club, @trip)
      assert_redirected_to club_trip_unlock_path(@club, @trip, "beds")
      follow_redirect!
      assert_response :success
      assert_select "h1", text: "Beds"
      assert_select "form[action=?]", club_trip_unlock_checkout_path(@club, @trip, "beds") # the buy path
      assert_select "form[action=?]", club_trip_unlock_comp_path(@club, @trip, "beds"), count: 0 # no free comp for a club admin
    end
  end

  test "with monetization on a TripUnlock row grants access to the feature" do
    with_monetization do
      login(@admin_acct)
      @trip.trip_unlocks.create!(feature: "tournament")
      get club_trip_tournament_path(@club, @trip)
      assert_response :success
    end
  end

  test "with monetization on the dashboard renders gated controls as locked" do
    with_monetization do
      login(@admin_acct)
      get club_dashboard_path(@club)
      assert_response :success
      assert_select "a[href=?]", club_trip_unlock_path(@club, @trip, "beds")
      assert_select "a[href=?]", club_trip_unlock_path(@club, @trip, "tournament")
      assert_select "a[href=?]", club_trip_unlock_path(@club, @trip, "email_automation")
      assert_includes response.body, "🔒"
      # The working feature links are gone while locked.
      assert_select "a[href=?]", club_trip_bed_assignments_path(@club, @trip), count: 0
    end
  end

  test "an unlocked feature on the dashboard is a plain working link again" do
    with_monetization do
      @trip.trip_unlocks.create!(feature: "beds")
      login(@admin_acct)
      get club_dashboard_path(@club)
      assert_select "a[href=?]", club_trip_bed_assignments_path(@club, @trip)
      assert_select "a[href=?]", club_trip_unlock_path(@club, @trip, "beds"), count: 0
    end
  end

  # --- The comp path: platform operators only (a free paywall bypass, not self-serve) ---

  test "a platform operator sees the comp button and comps an unlock scoped to them" do
    with_monetization do
      login(@operator_acct)
      get club_trip_unlock_path(@club, @trip, "beds")
      assert_select "form[action=?]", club_trip_unlock_comp_path(@club, @trip, "beds")

      assert_difference -> { @trip.trip_unlocks.count }, 1 do
        post club_trip_unlock_comp_path(@club, @trip, "beds")
      end
      assert_redirected_to club_trip_bed_assignments_path(@club, @trip)
      unlock = @trip.trip_unlocks.find_by(feature: "beds")
      assert unlock.comped
      assert_equal 0, unlock.price_cents
      assert_equal @operator.id, unlock.purchased_by_id
    end
  end

  test "a club owner or admin cannot comp, nor see the comp button" do
    with_monetization do
      login(@owner_acct)
      get club_trip_unlock_path(@club, @trip, "tournament")
      assert_select "form[action=?]", club_trip_unlock_comp_path(@club, @trip, "tournament"), count: 0

      assert_no_difference -> { @trip.trip_unlocks.count } do
        post club_trip_unlock_comp_path(@club, @trip, "tournament")
      end
      assert_response :not_found
    end
  end

  test "comping history unlocks it at the club level, not on the trip" do
    with_monetization do
      login(@operator_acct)
      assert_difference -> { @club.club_unlocks.count }, 1 do
        assert_no_difference -> { @trip.trip_unlocks.count } do
          post club_trip_unlock_comp_path(@club, @trip, "history")
        end
      end
      assert @club.reload.unlocked?("history")
      assert @trip.unlocked?("history")
    end
  end

  test "a default golfer cannot reach the upsell or comp an unlock" do
    with_monetization do
      login(@member_acct)
      get club_trip_unlock_path(@club, @trip, "beds")
      assert_redirected_to club_dashboard_path(@club)
      assert_no_difference -> { @trip.trip_unlocks.count } do
        post club_trip_unlock_comp_path(@club, @trip, "beds")
      end
    end
  end

  test "checkout sends the admin to Stripe and does not unlock until the webhook" do
    with_monetization do
      login(@admin_acct)
      fake = Stripe::Checkout::Session.construct_from(id: "cs_test_1", url: "https://stripe.test/pay/cs_test_1")
      assert_no_difference -> { @trip.trip_unlocks.count } do
        stub_method(Stripe::Checkout::Session, :create, fake) do
          post club_trip_unlock_checkout_path(@club, @trip, "beds")
        end
      end
      assert_redirected_to "https://stripe.test/pay/cs_test_1"
    end
  end

  test "comping is idempotent and does not duplicate the unlock" do
    with_monetization do
      login(@operator_acct)
      @trip.trip_unlocks.create!(feature: "beds")
      assert_no_difference -> { @trip.trip_unlocks.count } do
        post club_trip_unlock_comp_path(@club, @trip, "beds")
      end
    end
  end

  test "an unknown feature in the unlock path is a 404" do
    with_monetization do
      login(@admin_acct)
      get club_trip_unlock_path(@club, @trip, "bogus")
      assert_response :not_found
    end
  end

  # --- Tenant isolation ---

  test "another club's admin cannot reach or comp this trip's unlocks" do
    with_monetization do
      other_club = Club.create!(name: "New York")
      other_acct = Account.create!(first_name: "Carmine", email: "carmine@lupertazzi.test", password: @pw)
      Golfer.create!(account: other_acct, club: other_club, role: :owner)
      login(other_acct)

      get club_trip_unlock_path(@club, @trip, "beds")
      assert_response :not_found
      assert_no_difference -> { @trip.trip_unlocks.count } do
        post club_trip_unlock_comp_path(@club, @trip, "beds")
      end
      assert_response :not_found
    end
  end
end
