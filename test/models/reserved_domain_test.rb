require "test_helper"

class ReservedDomainTest < ActiveSupport::TestCase
  test "reserved? flags reserved test TLDs but not real domains" do
    assert ReservedDomain.reserved?("tony@dimeo.test")
    assert ReservedDomain.reserved?("x@foo.localhost")
    assert_not ReservedDomain.reserved?("tony@example.com")
    assert_not ReservedDomain.reserved?("a@b.golf")
  end

  test "delivering_email cancels a send to a reserved address" do
    mail = Mail.new(to: "tony@dimeo.test", from: "x@kpc.golf")
    mail.perform_deliveries = true
    ReservedDomain.delivering_email(mail)
    assert_not mail.perform_deliveries
  end

  test "delivering_email leaves a real recipient alone" do
    mail = Mail.new(to: "tony@example.com", from: "x@kpc.golf")
    mail.perform_deliveries = true
    ReservedDomain.delivering_email(mail)
    assert mail.perform_deliveries
    assert_equal [ "tony@example.com" ], mail.to
  end

  test "delivering_email drops only the reserved recipients from a mixed send" do
    mail = Mail.new(to: [ "real@example.com", "demo@dimeo.test" ], from: "x@kpc.golf")
    mail.perform_deliveries = true
    ReservedDomain.delivering_email(mail)
    assert mail.perform_deliveries
    assert_equal [ "real@example.com" ], mail.to
  end
end
