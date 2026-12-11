require "csv"

module Platform
  # The captured email list is the monetizable asset, so the operator can pull it as a CSV,
  # split into segments via ?segment=: the whole list (all, the default, also ?club_id=-scoped),
  # just owners, every member, or the concierge leads. Read-only, like the rest of the platform
  # surface; the people segments dedupe by person (Account) and every query is .real-scoped so
  # reserved-domain demo data never leaves the building. See ReservedDomain.
  class ExportsController < BaseController
    ACCOUNT_HEADERS   = [ "First name", "Last name", "Email", "Clubs", "Joined" ].freeze
    CONCIERGE_HEADERS = [ "Name", "Email", "Group size", "Status", "Came in" ].freeze
    SEGMENTS          = %w[all owners members concierge].freeze

    def accounts
      case segment
      when "concierge"
        send_csv(concierge_csv, "kpc-concierge-leads.csv")
      when "owners"
        send_csv(accounts_csv(Account.with_real_club_role(:owner)), "kpc-emails-owners.csv")
      when "members"
        send_csv(accounts_csv(Account.in_real_clubs), "kpc-emails-members.csv")
      else
        all_accounts
      end
    end

    private

    def segment
      SEGMENTS.include?(params[:segment]) ? params[:segment] : "all"
    end

    # The whole list, optionally scoped to one club for the drill-down's per-club export.
    def all_accounts
      if params[:club_id].present?
        club = Club.find(params[:club_id])
        send_csv(accounts_csv(club.accounts), "kpc-emails-#{club.slug}.csv")
      else
        send_csv(accounts_csv(Account.real), "kpc-emails-all.csv")
      end
    end

    def accounts_csv(accounts)
      accounts = accounts.includes(golfers: :club).order(:created_at)
      CSV.generate do |out|
        out << ACCOUNT_HEADERS
        accounts.each { |account| out << account_row(account) }
      end
    end

    def concierge_csv
      CSV.generate do |out|
        out << CONCIERGE_HEADERS
        ConciergeInquiry.real.order(created_at: :desc).each { |lead| out << concierge_row(lead) }
      end
    end

    def account_row(account)
      [
        account.first_name,
        account.last_name,
        account.email,
        account.golfers.map { |g| g.club.name }.join("; "),
        account.created_at.to_date.iso8601
      ]
    end

    def concierge_row(lead)
      [
        lead.name,
        lead.email,
        lead.group_size,
        lead.status,
        lead.created_at.to_date.iso8601
      ]
    end

    def send_csv(csv, filename)
      send_data csv, filename: filename, type: "text/csv", disposition: "attachment"
    end
  end
end
