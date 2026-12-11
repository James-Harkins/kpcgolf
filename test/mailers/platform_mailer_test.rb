require "test_helper"

class PlatformMailerTest < ActionMailer::TestCase
  setup do
    @account = Account.create!(first_name: "Tony", last_name: "Soprano", email: "tony@example.com", password: "longenoughpass1")
  end

  test "broadcast greets the account by first name and renders the markdown body" do
    mail = PlatformMailer.broadcast(@account, "Big news", "A **bold** update for [everyone](https://kpc.golf).")
    assert_equal [ "tony@example.com" ], mail.to
    assert_equal "Big news", mail.subject

    html = mail.html_part.body.decoded
    assert_match "Hey <strong>Tony</strong>", html
    assert_match "<strong>bold</strong>", html
    assert_match "https://kpc.golf", html
  end

  test "broadcast carries no club name or pay instructions, just the KPC footer" do
    mail = PlatformMailer.broadcast(@account, "Hi", "No club here.")
    html = mail.html_part.body.decoded
    assert_match "KPC Golf · powered by KPC", html
    assert_no_match(/venmo/i, html)
    assert_no_match(/paypal/i, html)
  end
end
