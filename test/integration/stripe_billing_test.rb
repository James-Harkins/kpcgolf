require "test_helper"

# Per-trip-unlock billing: Checkout session creation (single feature and the bundle) and the
# webhook that grants the TripUnlock rows. Stripe itself is stubbed, so nothing hits the network.
class StripeBillingTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "North Jersey")
    @owner_acct = Account.create!(first_name: "Tony", email: "tony@dimeo.test", password: @pw)
    @owner = Golfer.create!(account: @owner_acct, club: @club, role: :owner)
    @admin_acct = Account.create!(first_name: "Paulie", email: "paulie@dimeo.test", password: @pw)
    @admin = Golfer.create!(account: @admin_acct, club: @club, role: :admin)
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

  def capture_checkout(**post_args)
    captured = {}
    fake = Stripe::Checkout::Session.construct_from(id: "cs_test_1", url: "https://stripe.test/pay")
    creator = ->(**args) { captured.replace(args); fake }
    stub_method(Stripe::Checkout::Session, :create, creator) do
      post club_trip_unlock_checkout_path(@club, @trip, post_args.delete(:feature), **post_args)
    end
    captured
  end

  def webhook_event(features:, amount:, purchaser: @admin, session_id: "cs_test_1")
    {
      "type" => "checkout.session.completed",
      "data" => { "object" => {
        "id" => session_id,
        "amount_total" => amount,
        "metadata" => {
          "kind" => "trip_unlock", "trip_id" => @trip.id.to_s, "club_id" => @club.id.to_s,
          "features" => features, "purchased_by_id" => purchaser&.id.to_s
        }
      } }
    }
  end

  def post_webhook(event)
    stub_method(Stripe::Webhook, :construct_event, event) do
      post stripe_webhooks_path, headers: { "Stripe-Signature" => "t=1,v1=sig" }, params: "{}"
    end
  end

  # --- Checkout session creation ---

  test "single-feature checkout builds a session priced at that feature" do
    with_monetization do
      login(@admin_acct)
      args = capture_checkout(feature: "beds")
      assert_equal "payment", args[:mode]
      assert_equal TripUnlock::PRICES["beds"], args[:line_items].first[:price_data][:unit_amount]
      assert_equal "beds", args[:metadata][:features]
      assert_equal @admin.id, args[:metadata][:purchased_by_id]
      assert_equal @trip.id, args[:metadata][:trip_id]
      assert_redirected_to "https://stripe.test/pay"
    end
  end

  test "bundle checkout builds a session priced at the bundle covering every feature" do
    with_monetization do
      login(@admin_acct)
      args = capture_checkout(feature: "beds", bundle: 1)
      assert_equal TripUnlock::BUNDLE_PRICE, args[:line_items].first[:price_data][:unit_amount]
      assert_equal Trip::FEATURES.sort, args[:metadata][:features].split(",").sort
    end
  end

  test "checkout falls back to the upsell when Stripe errors" do
    with_monetization do
      login(@admin_acct)
      raiser = ->(**_args) { raise Stripe::StripeError, "no keys" }
      stub_method(Stripe::Checkout::Session, :create, raiser) do
        post club_trip_unlock_checkout_path(@club, @trip, "beds")
      end
      assert_redirected_to club_trip_unlock_path(@club, @trip, "beds")
      assert_equal 0, @trip.trip_unlocks.count
    end
  end

  test "checkout skips Stripe when the feature is already unlocked" do
    with_monetization do
      @trip.trip_unlocks.create!(feature: "beds")
      login(@admin_acct)
      called = false
      stub_method(Stripe::Checkout::Session, :create, ->(**_a) { called = true }) do
        post club_trip_unlock_checkout_path(@club, @trip, "beds")
      end
      assert_not called
      assert_redirected_to club_trip_bed_assignments_path(@club, @trip)
    end
  end

  # --- Webhook grants ---

  test "a completed checkout webhook grants the purchased feature with its charge" do
    assert_difference -> { @trip.trip_unlocks.count }, 1 do
      post_webhook(webhook_event(features: "beds", amount: 2900))
    end
    assert_response :ok
    unlock = @trip.trip_unlocks.find_by(feature: "beds")
    assert_not unlock.comped
    assert_equal 2900, unlock.price_cents
    assert_equal @admin.id, unlock.purchased_by_id
    assert_equal "cs_test_1", unlock.stripe_checkout_session_id
  end

  test "a bundle webhook grants the per-trip features and the club's history, summing to the charge" do
    assert_difference -> { @trip.trip_unlocks.count }, Trip::PER_TRIP_FEATURES.size do
      assert_difference -> { @club.club_unlocks.count }, ClubUnlock::FEATURES.size do
        post_webhook(webhook_event(features: Trip::FEATURES.join(","), amount: TripUnlock::BUNDLE_PRICE))
      end
    end
    assert_equal Trip::PER_TRIP_FEATURES.sort, @trip.trip_unlocks.pluck(:feature).sort
    assert_equal ClubUnlock::FEATURES.sort, @club.club_unlocks.pluck(:feature).sort
    total = @trip.trip_unlocks.sum(:price_cents) + @club.club_unlocks.sum(:price_cents)
    assert_equal TripUnlock::BUNDLE_PRICE, total
  end

  test "a history webhook grants a club-level unlock, not a per-trip unlock" do
    assert_difference -> { @club.club_unlocks.count }, 1 do
      assert_no_difference -> { @trip.trip_unlocks.count } do
        post_webhook(webhook_event(features: "history", amount: ClubUnlock::PRICES["history"]))
      end
    end
    unlock = @club.club_unlocks.find_by(feature: "history")
    assert_equal ClubUnlock::PRICES["history"], unlock.price_cents
    assert_equal @admin.id, unlock.purchased_by_id
  end

  test "a retried webhook does not duplicate the unlock" do
    post_webhook(webhook_event(features: "beds", amount: 2900))
    assert_no_difference -> { @trip.trip_unlocks.count } do
      post_webhook(webhook_event(features: "beds", amount: 2900))
    end
  end

  test "a bad signature is rejected and grants nothing" do
    assert_no_difference -> { TripUnlock.count } do
      stub_method(Stripe::Webhook, :construct_event, ->(*) { raise Stripe::SignatureVerificationError.new("bad", "sig") }) do
        post stripe_webhooks_path, headers: { "Stripe-Signature" => "bad" }, params: "{}"
      end
    end
    assert_response :bad_request
  end

  test "a webhook of another kind is acknowledged but grants nothing" do
    event = webhook_event(features: "beds", amount: 2900)
    event["data"]["object"]["metadata"]["kind"] = "golfer_payment"
    assert_no_difference -> { TripUnlock.count } do
      post_webhook(event)
    end
    assert_response :ok
  end

  test "a purchaser id from another club is dropped, the unlock still lands unattributed" do
    other_acct = Account.create!(first_name: "Carmine", email: "carmine@lupertazzi.test", password: @pw)
    other = Golfer.create!(account: other_acct, club: Club.create!(name: "New York"), role: :owner)
    post_webhook(webhook_event(features: "beds", amount: 2900, purchaser: other))
    unlock = @trip.trip_unlocks.find_by(feature: "beds")
    assert_not_nil unlock
    assert_nil unlock.purchased_by_id
  end
end
