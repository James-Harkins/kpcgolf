module ApplicationCable
  # Every websocket connection is identified by the signed-in account, read from the
  # signed :cable_account_id cookie the HTTP app sets at login. An unauthenticated
  # connection is rejected, so no channel can ever be subscribed to without a known
  # account. Club scoping is then enforced per channel (see Channel), not here.
  class Connection < ActionCable::Connection::Base
    identified_by :current_account

    def connect
      self.current_account = find_verified_account
    end

    private

    def find_verified_account
      Account.find_by(id: cookies.signed[:cable_account_id]) || reject_unauthorized_connection
    end
  end
end
