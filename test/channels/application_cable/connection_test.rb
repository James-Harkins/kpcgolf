require "test_helper"

module ApplicationCable
  class ConnectionTest < ActionCable::Connection::TestCase
    test "connects as the account in the signed cable cookie" do
      account = Account.create!(first_name: "Cable", email: "cable@example.com", password: "longenoughpass1")
      cookies.signed[:cable_account_id] = account.id

      connect

      assert_equal account.id, connection.current_account.id
    end

    test "rejects a connection with no cable cookie" do
      assert_reject_connection { connect }
    end

    test "rejects a connection whose account no longer exists" do
      cookies.signed[:cable_account_id] = 999_999

      assert_reject_connection { connect }
    end
  end
end
