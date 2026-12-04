require "test_helper"

class ConciergeMailerTest < ActionMailer::TestCase
  test "the inquiry email renders the branded shell with no club" do
    mail = ConciergeMailer.inquiry(name: "Mike", email: "mike@example.com", group_size: "24", message: "Run my trip")
    assert_equal "Concierge inquiry from Mike", mail.subject

    html = mail.html_part.body.decoded
    assert_includes html, "New concierge inquiry"
    assert_includes html, "background-color:#047857" # branded emerald header
    assert_includes html, "powered by KPC"
    assert_includes html, "mike@example.com"

    assert_includes mail.text_part.body.decoded, "Run my trip"
  end
end
