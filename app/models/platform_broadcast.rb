# A platform-operator broadcast (James-only) that deliberately crosses the normal per-club
# tenant isolation to email golfers across every club. Tableless: it validates the chosen
# audience and carries the subject/body, but the send runs through PlatformBroadcastJob +
# PlatformMailer. Every audience is .real-scoped (see ReservedDomain) so demo/test data never
# receives a broadcast, recipients are deduped by person (Account), the whole-list "everyone"
# audience refuses to resolve without an explicit confirmation, and the individual-golfer ids
# are read ONLY when that audience is active (defense behind the client clearing them).
class PlatformBroadcast
  include ActiveModel::Model

  AUDIENCES = %w[everyone owners admins club individual].freeze

  attr_accessor :audience, :subject, :body, :club_id, :confirm_everyone
  attr_writer :individual_ids

  validates :audience, inclusion: { in: AUDIENCES }
  validates :subject, :body, presence: true
  validate :club_present_for_club_audience
  validate :individuals_present_for_individual_audience
  validate :everyone_confirmed

  # Normalized to a deduped list of positive integers; blanks and zeros dropped.
  def individual_ids
    Array(@individual_ids).map(&:to_i).reject(&:zero?).uniq
  end

  # The deduped recipient accounts for the chosen audience. Individual ids are honored only
  # for the individual audience, and every branch is .real-scoped.
  def recipients
    case audience
    when "everyone"   then Account.in_real_clubs
    when "owners"     then Account.with_real_club_role(:owner)
    when "admins"     then Account.with_real_club_role([ :owner, :admin ])
    when "club"       then club ? Account.in_club(club) : Account.none
    when "individual" then Account.in_real_clubs.where(id: individual_ids)
    else Account.none
    end
  end

  def recipient_ids
    recipients.ids
  end

  def confirm_everyone?
    ActiveModel::Type::Boolean.new.cast(confirm_everyone)
  end

  # Looked up through Club.real so a demo (or bogus) club id can't be targeted.
  def club
    return nil if club_id.blank?

    @club ||= Club.real.find_by(id: club_id)
  end

  private

  def club_present_for_club_audience
    return unless audience == "club"

    errors.add(:club_id, "is required") unless club
  end

  def individuals_present_for_individual_audience
    return unless audience == "individual"

    errors.add(:individual_ids, "must include at least one golfer") if individual_ids.empty?
  end

  def everyone_confirmed
    return unless audience == "everyone"

    errors.add(:base, "Please confirm you want to email every user.") unless confirm_everyone?
  end
end
