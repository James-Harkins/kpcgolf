require "test_helper"

class PasswordResetsTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @pw = "longenoughpass1"
    @account = Account.create!(first_name: "Al", email: "al@example.com", password: @pw)
  end

  test "requesting a reset emails a known account" do
    assert_enqueued_email_with GolferMailer, :password_reset, args: ->(a) { a[0] == @account } do
      post password_resets_path, params: { email: "al@example.com" }
    end
    assert_redirected_to login_path
  end

  test "requesting a reset for an unknown email stays quiet" do
    assert_no_enqueued_emails do
      post password_resets_path, params: { email: "nobody@example.com" }
    end
    assert_redirected_to login_path
  end

  test "a valid token sets a new password and signs the account in" do
    token = @account.generate_password_reset!
    get edit_password_reset_path(token)
    assert_response :success

    patch password_reset_path(token), params: { account: { password: "brandnewpass123", password_confirmation: "brandnewpass123" } }
    assert_redirected_to root_path
    assert @account.reload.authenticate("brandnewpass123")
    assert_nil @account.reset_digest
  end

  test "an invalid token sends the user to request a fresh link" do
    get edit_password_reset_path("garbage")
    assert_redirected_to new_password_reset_path
    assert_match "no longer valid", flash[:alert]
  end

  test "an expired token reports expiry and sends the user to request a fresh link" do
    token = @account.generate_password_reset!
    @account.update_column(:reset_sent_at, (Account.password_reset_window + 1.hour).ago)
    get edit_password_reset_path(token)
    assert_redirected_to new_password_reset_path
    assert_match "expired", flash[:alert]
  end

  test "the reset window is configurable via the environment" do
    original = ENV["PASSWORD_RESET_WINDOW_HOURS"]
    ENV["PASSWORD_RESET_WINDOW_HOURS"] = "48"
    assert_equal 48.hours, Account.password_reset_window
  ensure
    ENV["PASSWORD_RESET_WINDOW_HOURS"] = original
  end
end
