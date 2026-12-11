require "test_helper"

class ClubTest < ActiveSupport::TestCase
  setup do
    @club = Club.create!(name: "Club A")
    @admin = Golfer.create!(
      account: Account.create!(first_name: "T", email: "t@example.com", password: "longenoughpass1"),
      club: @club, role: :owner
    )
  end

  test "payment_details_ready? needs a treasurer and at least one payment handle" do
    assert_not @club.payment_details_ready?, "no treasurer yet"

    @club.update!(treasurer: @admin)
    assert_not @club.payment_details_ready?, "treasurer but no handle"

    @club.update!(treasurer_venmo: "@club-a")
    assert @club.payment_details_ready?

    @club.update!(treasurer_venmo: nil, treasurer_paypal: "club-a@paypal.me")
    assert @club.payment_details_ready?, "a PayPal handle alone is enough"
  end
end
