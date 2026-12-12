class Golfer < ApplicationRecord
  belongs_to :account
  belongs_to :club, inverse_of: :golfers

  has_many :golfer_trips, dependent: :destroy
  has_many :golfer_nights, dependent: :destroy
  has_many :golfer_rounds, dependent: :destroy
  has_many :tournament_assignments, dependent: :destroy
  has_many :expenses, dependent: :destroy
  has_many :bed_alert_opt_outs, dependent: :destroy
  has_many :trip_photos, dependent: :destroy
  has_many :trips, through: :golfer_trips
  has_many :nights, through: :golfer_nights
  has_many :rounds, through: :golfer_rounds

  # Per-club role. `owner` replaces the single site admin; `admin` is the club committee.
  enum :role, { default: 0, admin: 1, owner: 2 }

  # Golfers whose club is real (not a reserved-domain demo club). Used to build the deduped
  # platform-broadcast audiences, which must never reach demo data. See ReservedDomain.
  scope :in_real_clubs, -> { where(club_id: Club.real.select(:id)) }

  validates :account_id, uniqueness: { scope: :club_id }

  # A club must always have exactly one owner. These guard the invariant at the model
  # level (belt-and-suspenders behind the controller discipline); the only legitimate
  # way to move ownership is MembersController#transfer_ownership_to, which promotes the
  # new owner before demoting the old one so another owner always exists.
  before_destroy :guard_last_owner
  validate :club_keeps_an_owner
  # A role change hands the golfer a different first-run walkthrough, so clear the flag
  # when the role moves; the new owner/admin is walked through their new powers next visit.
  after_update :reset_walkthrough_on_role_change

  delegate :email, :name, to: :account

  def admin_or_owner?
    admin? || owner?
  end

  # First-run onboarding: the role-specific walkthrough auto-shows on the dashboard until
  # it's been seen (or until the golfer's role changes, which clears the flag).
  def walkthrough_pending?
    walkthrough_seen_at.nil?
  end

  def mark_walkthrough_seen!
    update_column(:walkthrough_seen_at, Time.current)
  end

  # Clubs that don't use nicknames show legal first/last names everywhere instead.
  def display_name
    return name unless club.uses_nicknames?

    nickname.presence || name
  end

  # Emails address a golfer by nickname only (never their legal first/last name), unless
  # the club has nicknames turned off, in which case we fall back to the first name.
  def email_name
    return account.first_name unless club.uses_nicknames?

    nickname.presence || account.first_name
  end

  # --- Cost calculation (ported from ~/kpc Golfer) ---
  # Gross = attended night costs + attended round costs, filtered to one trip.
  # Full-trip golfers get the first night comped.

  def trip_nights_total_cost(trip_id)
    nights.where(trip_id: trip_id).sum(:cost)
  end

  def trip_rounds_total_cost(trip_id)
    rounds.where(trip_id: trip_id).sum(:cost)
  end

  def trip_gross_total_cost(trip_id)
    trip_nights_total_cost(trip_id) + trip_rounds_total_cost(trip_id)
  end

  def trip_net_total_cost(trip_id)
    golfer_trip = golfer_trips.find_by(trip_id: trip_id)
    if golfer_trip&.is_full_trip && golfer_trip.trip.first_night_free?
      trip_gross_total_cost(trip_id) - trip_first_night_cost(golfer_trip)
    else
      trip_gross_total_cost(trip_id)
    end
  end

  # Canonicalized to date order (the admin-edit path's rule in ~/kpc), nil-safe.
  def trip_first_night_cost(golfer_trip)
    golfer_trip.trip.nights.order(:stay_on).first&.cost || 0
  end

  # --- Career history (read-only aggregates for the golfer's career page) ---

  # The golfer's registered trips, newest first (by the trip's start date; undated last).
  def career_golfer_trips
    golfer_trips.includes(:trip, :bed).to_a
                .sort_by { |gt| [ gt.trip.start_date || Date.new(0), gt.trip_id ] }
                .reverse
  end

  def career_trip_count
    golfer_trips.count
  end

  def career_rounds_played
    golfer_rounds.count
  end

  def career_nights
    golfer_nights.count
  end

  # Every non-blank round score the golfer has recorded, across all trips.
  def career_scores
    golfer_rounds.where.not(score: nil).pluck(:score)
  end

  def career_low_round
    career_scores.min
  end

  def career_scoring_average
    scores = career_scores
    return nil if scores.empty?

    (scores.sum.to_f / scores.size).round(1)
  end

  # Wins / losses / ties across every tournament matchup the golfer has played.
  def career_tournament_record
    golfer_trips.each_with_object({ wins: 0, losses: 0, ties: 0 }) do |gt, acc|
      rec = gt.tournament_record
      acc[:wins] += rec[:wins]
      acc[:losses] += rec[:losses]
      acc[:ties] += rec[:ties]
    end
  end

  # Win rate over decided matchups, counting a tie as half a win; nil with no record.
  def career_tournament_win_rate
    rec = career_tournament_record
    decided = rec[:wins] + rec[:losses] + rec[:ties]
    return nil if decided.zero?

    ((rec[:wins] + (rec[:ties] * 0.5)) / decided).round(3)
  end

  # Consecutive most-recent club trips (chronological) the golfer attended, ending at the
  # club's latest dated trip. A miss on the most recent trip makes the streak 0.
  def attendance_streak
    dated = club.trips.to_a.select { |t| t.start_date.present? }.sort_by(&:start_date)
    attended = golfer_trips.pluck(:trip_id).to_set
    streak = 0
    dated.reverse_each do |trip|
      break unless attended.include?(trip.id)

      streak += 1
    end
    streak
  end

  private

  def guard_last_owner
    return unless owner? && !other_owner_exists?

    errors.add(:base, "A club must always have an owner.")
    throw :abort
  end

  def club_keeps_an_owner
    return unless persisted? && role_changed? && role_was == "owner"
    return if other_owner_exists?

    errors.add(:base, "A club must always have an owner.")
  end

  # update_column skips callbacks, so this won't recurse; only writes when there's a flag
  # to clear.
  def reset_walkthrough_on_role_change
    return unless saved_change_to_role? && walkthrough_seen_at.present?

    update_column(:walkthrough_seen_at, nil)
  end

  def other_owner_exists?
    club.golfers.where(role: :owner).where.not(id: id).exists?
  end
end
