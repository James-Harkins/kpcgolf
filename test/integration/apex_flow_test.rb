require "test_helper"

class ApexFlowTest < ActionDispatch::IntegrationTest
  test "landing page renders with the start CTA" do
    get root_path
    assert_response :success
    assert_select "a", text: "Start your club"
  end

  test "start your club creates account, club and owner golfer, then asks to confirm the email" do
    assert_difference [ "Account.count", "Club.count", "Golfer.count" ], 1 do
      post clubs_path, params: {
        account: { first_name: "Mike", email: "mike@example.com", password: "longenoughpass1", password_confirmation: "longenoughpass1" },
        club: { name: "Mikes Crew" }
      }
    end
    assert_redirected_to login_path
    account = Account.find_by(email: "mike@example.com")
    assert_not account.confirmed?, "a brand-new signup is unconfirmed until it clicks the link"
    assert_equal "owner", account.golfers.first.role
  end

  test "invalid signup re-renders the form without creating records" do
    assert_no_difference "Account.count" do
      post clubs_path, params: {
        account: { first_name: "Mike", email: "bad", password: "short" },
        club: { name: "" }
      }
    end
    assert_response :unprocessable_entity
  end

  test "a filled honeypot rejects the signup without creating anything" do
    assert_no_difference [ "Account.count", "Club.count" ] do
      post clubs_path, params: {
        account: { first_name: "Bot", email: "bot@example.com", password: "longenoughpass1", password_confirmation: "longenoughpass1" },
        club: { name: "Legit Crew" },
        company: "filled-by-a-bot"
      }
    end
    assert_response :unprocessable_entity
  end

  test "a club name containing a link is rejected" do
    assert_no_difference "Club.count" do
      post clubs_path, params: {
        account: { first_name: "Mike", email: "mike@example.com", password: "longenoughpass1", password_confirmation: "longenoughpass1" },
        club: { name: "Scam Service http://myxa.cc" }
      }
    end
    assert_response :unprocessable_entity
  end

  test "signing up with a taken email does not reveal that the email is registered" do
    Account.create!(first_name: "Taken", email: "taken@example.com", password: "longenoughpass1")
    assert_no_difference "Account.count" do
      post clubs_path, params: {
        account: { first_name: "Mike", email: "taken@example.com", password: "longenoughpass1", password_confirmation: "longenoughpass1" },
        club: { name: "Mikes Crew" }
      }
    end
    assert_response :unprocessable_entity
    assert_no_match(/already been taken/i, response.body)
    assert_match(/sign in or reset your password/i, response.body)
  end

  test "sign in then sign out" do
    acct = Account.create!(first_name: "Mike", email: "mike@example.com", password: "longenoughpass1")
    club = Club.create!(name: "Crew")
    Golfer.create!(account: acct, club: club, role: :owner)

    post login_path, params: { email: "mike@example.com", password: "longenoughpass1" }
    assert_redirected_to club_dashboard_path(club)

    delete logout_path
    assert_redirected_to root_path
  end

  test "bad credentials are rejected" do
    Account.create!(first_name: "Mike", email: "mike@example.com", password: "longenoughpass1")
    post login_path, params: { email: "mike@example.com", password: "wrongpassword1" }
    assert_response :unprocessable_entity
  end

  test "concierge inquiry is persisted and enqueues an email to the concierge inbox" do
    assert_difference -> { ConciergeInquiry.count }, 1 do
      assert_enqueued_emails 1 do
        post concierge_path, params: {
          concierge_inquiry: { name: "Mike", email: "mike@example.com", group_size: "24", message: "Run my trip please" }
        }
      end
    end
    assert_redirected_to root_path
    inquiry = ConciergeInquiry.last
    assert_equal "mike@example.com", inquiry.email
    assert_equal "24", inquiry.group_size
  end

  test "an invalid concierge inquiry is neither saved nor emailed" do
    assert_no_difference -> { ConciergeInquiry.count } do
      assert_no_enqueued_emails do
        post concierge_path, params: { concierge_inquiry: { name: "", email: "", message: "" } }
      end
    end
    assert_response :unprocessable_entity
  end

  test "a honeypot-tripped concierge inquiry is silently dropped" do
    assert_no_difference -> { ConciergeInquiry.count } do
      assert_no_enqueued_emails do
        post concierge_path, params: {
          concierge_inquiry: { name: "Bot", email: "bot@example.com", group_size: "9", message: "hi", website: "http://spam.example" }
        }
      end
    end
    assert_redirected_to root_path
  end

  test "a concierge inquiry with a link is rejected" do
    assert_no_difference -> { ConciergeInquiry.count } do
      assert_no_enqueued_emails do
        post concierge_path, params: {
          concierge_inquiry: { name: "SCAM SERVICE https://myxa.cc", email: "x@example.com", group_size: "20", message: "hi" }
        }
      end
    end
    assert_response :unprocessable_entity
  end
end
