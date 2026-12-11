require "csv"

module Platform
  # The captured email list is the monetizable asset, so the operator can pull it as a
  # CSV: all accounts, or scoped to one club via ?club_id=. Read-only, like the rest of
  # the platform surface; it also doubles as a broadcast-from-outside escape hatch.
  class ExportsController < BaseController
    HEADERS = [ "First name", "Last name", "Email", "Clubs", "Joined" ].freeze

    def accounts
      if params[:club_id].present?
        club = Club.find(params[:club_id])
        accounts = club.accounts.includes(golfers: :club).order(:created_at)
        filename = "kpc-emails-#{club.slug}.csv"
      else
        accounts = Account.real.includes(golfers: :club).order(:created_at)
        filename = "kpc-emails-all.csv"
      end

      csv = CSV.generate do |out|
        out << HEADERS
        accounts.each { |account| out << account_row(account) }
      end

      send_data csv, filename: filename, type: "text/csv", disposition: "attachment"
    end

    private

    def account_row(account)
      [
        account.first_name,
        account.last_name,
        account.email,
        account.golfers.map { |g| g.club.name }.join("; "),
        account.created_at.to_date.iso8601
      ]
    end
  end
end
