require "test_helper"

# In-app golfer card payments via Stripe Connect: the club's opt-in onboarding, a golfer
# paying their own balance, and the webhook that records it. Stripe is stubbed throughout.
class ConnectPaymentsTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "North Jersey")
    @owner_acct = Account.create!(first_name: "Tony", email: "tony@dimeo.test", password: @pw)
    @owner = Golfer.create!(account: @owner_acct, club: @club, role: :owner)
    @member_acct = Account.create!(first_name: "Chris", email: "chris@dimeo.test", password: @pw)
    @member = Golfer.create!(account: @member_acct, club: @club, role: :default)

    @trip = @club.trips.create!(name: "Scottsdale 2027", starts_on: Date.current + 60)
    @trip.activate!
    @gt = GolferTrip.create!(golfer: @member, trip: @trip, cost: 300, balance: 300)
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  def connect_club!
    @club.update!(stripe_account_id: "acct_1", stripe_charges_enabled: true)
  end

  # --- Connect onboarding (owner) ---

  test "connecting creates an account, stores it, and sends the owner to onboarding" do
    login(@owner_acct)
    stub_method(Club, :create_stripe_account, "acct_new") do
      stub_method(Club, :stripe_onboarding_link, "https://connect.stripe.test/setup") do
        post club_connect_stripe_path(@club)
      end
    end
    assert_redirected_to "https://connect.stripe.test/setup"
    assert_equal "acct_new", @club.reload.stripe_account_id
    assert_not @club.stripe_charges_enabled
  end

  test "returning from Stripe records whether charges are enabled" do
    @club.update!(stripe_account_id: "acct_1")
    login(@owner_acct)
    stub_method(Club, :stripe_charges_enabled?, true) do
      get club_stripe_return_path(@club)
    end
    assert @club.reload.stripe_charges_enabled
    assert_redirected_to club_settings_path(@club)
  end

  test "disconnecting clears the connected account" do
    connect_club!
    login(@owner_acct)
    delete club_disconnect_stripe_path(@club)
    @club.reload
    assert_nil @club.stripe_account_id
    assert_not @club.stripe_charges_enabled
  end

  test "a non-owner admin cannot connect Stripe" do
    admin = Golfer.create!(account: Account.create!(first_name: "Paulie", email: "p@dimeo.test", password: @pw), club: @club, role: :admin)
    login(admin.account)
    post club_connect_stripe_path(@club)
    assert_redirected_to club_dashboard_path(@club)
  end

  # --- Golfer card payment ---

  test "a golfer starts a Connect direct charge for their own balance" do
    connect_club!
    login(@member_acct)
    captured = {}
    creator = ->(*args) { captured[:params] = args[0]; captured[:opts] = args[1]; Stripe::Checkout::Session.construct_from(url: "https://pay.stripe.test") }
    stub_method(Stripe::Checkout::Session, :create, creator) do
      post card_payment_club_golfer_trip_path(@club, @gt)
    end
    assert_redirected_to "https://pay.stripe.test"
    assert_equal "acct_1", captured[:opts][:stripe_account]
    assert_equal 30_000, captured[:params][:line_items].first[:price_data][:unit_amount]
    assert_equal "golfer_payment", captured[:params][:metadata][:kind]
    assert_equal @gt.id, captured[:params][:metadata][:golfer_trip_id]
  end

  test "a Stripe error starting a card payment fails gracefully without leaking the account id" do
    connect_club!
    login(@member_acct)
    raiser = ->(*) { raise Stripe::StripeError.new("provided key does not have access to account 'acct_1'") }
    stub_method(Stripe::Checkout::Session, :create, raiser) do
      post card_payment_club_golfer_trip_path(@club, @gt)
    end
    assert_redirected_to club_dashboard_path(@club)
    assert_match(/couldn't be started/i, flash[:alert])
    assert_no_match(/acct_1/, flash[:alert])
  end

  test "a golfer cannot start a payment against another golfer's reservation" do
    connect_club!
    other = Golfer.create!(account: Account.create!(first_name: "Bobby", email: "b@dimeo.test", password: @pw), club: @club, role: :default)
    other_gt = GolferTrip.create!(golfer: other, trip: @trip, cost: 300, balance: 300)
    login(@member_acct)
    post card_payment_club_golfer_trip_path(@club, other_gt)
    assert_response :not_found
  end

  test "card payment is refused when the club has not connected Stripe" do
    login(@member_acct)
    called = false
    stub_method(Stripe::Checkout::Session, :create, ->(*) { called = true }) do
      post card_payment_club_golfer_trip_path(@club, @gt)
    end
    assert_not called
    assert_redirected_to club_dashboard_path(@club)
  end

  test "card payment is refused when payments are locked for the trip" do
    connect_club!
    ENV["MONETIZATION_ENABLED"] = "true"
    login(@member_acct)
    called = false
    stub_method(Stripe::Checkout::Session, :create, ->(*) { called = true }) do
      post card_payment_club_golfer_trip_path(@club, @gt)
    end
    assert_not called
    assert_redirected_to club_dashboard_path(@club)
  ensure
    ENV.delete("MONETIZATION_ENABLED")
  end

  test "card payment is refused on a settled trip and a zero balance" do
    connect_club!
    login(@member_acct)
    @gt.payments.create!(amount: 300)
    @gt.recompute_balance!
    post card_payment_club_golfer_trip_path(@club, @gt)
    assert_redirected_to club_dashboard_path(@club)
    assert_equal 0, @gt.reload.payments.by_card.count
  end

  # --- Webhook records the payment ---

  def post_payment_webhook(golfer_trip:, club: @club, amount: 30_000, session_id: "cs_pay_1")
    event = { "type" => "checkout.session.completed", "data" => { "object" => {
      "id" => session_id, "amount_total" => amount,
      "metadata" => { "kind" => "golfer_payment", "club_id" => club.id.to_s,
                      "trip_id" => golfer_trip.trip_id.to_s, "golfer_trip_id" => golfer_trip.id.to_s }
    } } }
    stub_method(Stripe::Webhook, :construct_event, event) do
      post stripe_webhooks_path, headers: { "Stripe-Signature" => "sig" }, params: "{}"
    end
  end

  test "a golfer_payment webhook records a card payment and recomputes the balance" do
    assert_difference -> { @gt.payments.count }, 1 do
      post_payment_webhook(golfer_trip: @gt)
    end
    assert_response :ok
    payment = @gt.payments.order(:id).last
    assert_equal 300, payment.amount
    assert_equal "cs_pay_1", payment.stripe_checkout_session_id
    assert payment.card?
    @gt.reload
    assert_equal 0, @gt.balance
    assert @gt.is_paid
  end

  test "a retried golfer_payment webhook does not double-record" do
    post_payment_webhook(golfer_trip: @gt)
    assert_no_difference -> { @gt.payments.count } do
      post_payment_webhook(golfer_trip: @gt)
    end
  end

  test "a golfer_payment webhook will not post onto another club's reservation" do
    other_club = Club.create!(name: "New York")
    assert_no_difference -> { Payment.count } do
      post_payment_webhook(golfer_trip: @gt, club: other_club)
    end
  end

  # --- The card fee becomes an automatic committee expense ---

  test "a card payment auto-creates the card-fee expense on the committee's books" do
    post_payment_webhook(golfer_trip: @gt, amount: 30_000) # $300 paid by card
    fee = @trip.expenses.find_by(stripe_fee: true)
    assert fee, "expected an auto card-fee expense"
    assert_equal "Card processing fees", fee.description
    assert fee.amount.positive?
    assert_equal @trip.card_fee_estimate, fee.amount
    assert_includes @club.committee.ids, fee.golfer_id
    assert_equal fee.amount, @trip.total_expenses
  end

  test "more card payments grow the single fee expense rather than adding rows" do
    post_payment_webhook(golfer_trip: @gt, amount: 30_000, session_id: "cs_a")
    first_amount = @trip.expenses.where(stripe_fee: true).sole.amount

    g2 = Golfer.create!(account: Account.create!(first_name: "Vito", email: "vito@dimeo.test", password: @pw), club: @club, role: :default)
    gt2 = GolferTrip.create!(golfer: g2, trip: @trip, cost: 300, balance: 300)
    post_payment_webhook(golfer_trip: gt2, amount: 20_000, session_id: "cs_b")

    assert_equal 1, @trip.expenses.where(stripe_fee: true).count
    assert_operator @trip.expenses.where(stripe_fee: true).sole.amount, :>, first_amount
  end
end
