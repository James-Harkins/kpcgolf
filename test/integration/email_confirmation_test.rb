require "test_helper"

class EmailConfirmationTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup { @pw = "longenoughpass1" }

  def pending_account(email)
    account = Account.new(first_name: "New", email: email, password: @pw)
    account.requires_confirmation = true
    account.save!
    account
  end

  test "accounts are confirmed by default, but a signup account requires confirmation" do
    assert Account.create!(first_name: "A", email: "a@example.com", password: @pw).confirmed?
    assert_not pending_account("b@example.com").confirmed?
  end

  test "an unconfirmed account cannot sign in and is sent a fresh link" do
    pending_account("c@example.com")

    assert_enqueued_emails 1 do
      post login_path, params: { email: "c@example.com", password: @pw }
    end
    assert_response :unprocessable_entity
    assert_match(/confirm your email/i, response.body)
    assert_nil session[:account_id]
  end

  test "a valid confirmation link confirms the account and signs it in" do
    account = pending_account("d@example.com")
    get confirmation_path(account.generate_confirmation!)

    assert account.reload.confirmed?
    assert_equal account.id, session[:account_id]
  end

  test "an invalid confirmation link sends you to request a fresh one" do
    get confirmation_path("not-a-real-token")
    assert_redirected_to new_confirmation_path
  end

  test "resending mails an unconfirmed account but not a confirmed one, and stays neutral" do
    pending_account("e@example.com")
    assert_enqueued_emails 1 do
      post confirmations_path, params: { email: "e@example.com" }
    end
    assert_redirected_to login_path

    Account.create!(first_name: "F", email: "f@example.com", password: @pw)
    assert_no_enqueued_emails do
      post confirmations_path, params: { email: "f@example.com" }
    end
  end

  test "setting a password via the emailed link also confirms the account" do
    account = pending_account("g@example.com")
    patch password_reset_path(account.generate_password_reset!),
      params: { account: { password: @pw, password_confirmation: @pw } }

    assert account.reload.confirmed?
  end
end
