# A read-only, cross-tenant growth report for the platform operator (James-only): how the
# captured email list, the club count, and trip signups have grown month over month. Tableless;
# it just buckets created_at timestamps. Every source is .real-scoped (see ReservedDomain) so the
# demo clubs never inflate the numbers, matching the overview's vitals. The record counts are
# small (hundreds), so the buckets are built in Ruby rather than with date_trunc SQL.
class PlatformGrowth
  MONTHS = 12

  Bucket = Struct.new(:label, :starts_on, :emails, :clubs, :signups, :cumulative_emails, keyword_init: true)

  def initialize(months: MONTHS, today: Date.current)
    @months = months
    @today = today
  end

  # Oldest month first, so a left-to-right chart reads forward in time.
  def buckets
    @buckets ||= build
  end

  # Running total of real accounts as of the end of the window (the headline list size).
  def total_emails
    buckets.last&.cumulative_emails.to_i
  end

  # New real accounts captured across the whole window.
  def emails_added
    buckets.sum(&:emails)
  end

  def clubs_added
    buckets.sum(&:clubs)
  end

  def signups_added
    buckets.sum(&:signups)
  end

  private

  def build
    months = month_starts
    window_start = months.first

    account_dates = Account.real.pluck(:created_at)
    club_dates    = Club.real.pluck(:created_at)
    signup_dates  = GolferTrip.where(trip_id: real_trip_ids).pluck(:created_at)

    # Seed the running total with everything captured before the window opened.
    cumulative = account_dates.count { |t| t.to_date < window_start }

    months.map do |month_start|
      month_end = month_start >> 1 # first day of the next month (exclusive upper bound)
      new_emails = account_dates.count { |t| in_month?(t, month_start, month_end) }
      cumulative += new_emails

      Bucket.new(
        label: month_start.strftime("%b %Y"),
        starts_on: month_start,
        emails: new_emails,
        clubs: club_dates.count { |t| in_month?(t, month_start, month_end) },
        signups: signup_dates.count { |t| in_month?(t, month_start, month_end) },
        cumulative_emails: cumulative
      )
    end
  end

  # The first day of each month in the window, oldest to newest, ending on the current month.
  def month_starts
    current = Date.new(@today.year, @today.month, 1)
    (0...@months).map { |n| current << (@months - 1 - n) }
  end

  def in_month?(timestamp, month_start, month_end)
    date = timestamp.to_date
    date >= month_start && date < month_end
  end

  def real_trip_ids
    Trip.where(club_id: Club.real.select(:id)).select(:id)
  end
end
