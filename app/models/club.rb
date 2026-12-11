class Club < ApplicationRecord
  has_many :golfers, dependent: :destroy, inverse_of: :club
  has_many :accounts, through: :golfers
  has_many :trips, dependent: :destroy
  has_many :golfer_trips, through: :trips
  has_many :courses, dependent: :destroy
  has_many :club_unlocks, dependent: :destroy

  # The committee member who collects golfer payments; chosen from the club's admins.
  belongs_to :treasurer, class_name: "Golfer", optional: true

  # The gating seam for club-level premium features (history). While monetization is off
  # everything is unlocked (free); when it's on, the feature needs a ClubUnlock row. Bought
  # once, it covers every trip the club has run or will run.
  def unlocked?(feature)
    return true unless Trip.monetization_enabled?

    club_unlocks.exists?(feature: feature.to_s)
  end

  # Trips that are live now: activated and not yet completed. A club can run several
  # concurrently, and each is its own hub on the dashboard.
  def active_trips
    trips.where(active: true, completed: false).order(:starts_on, :id)
  end

  before_validation :set_slug, on: :create
  before_validation :ensure_invite_token, on: :create

  # Spam bots stuff a URL payload into the club name from the public funnel; a real club
  # name never contains a link. (Mirrors ConciergeInquiry's anti-link guard.)
  NO_LINK_PATTERN = %r{https?://|www\.}i

  validates :name, presence: true, length: { maximum: 80 },
                   format: { without: NO_LINK_PATTERN, message: "can't contain a link" }
  validates :slug, presence: true, uniqueness: true,
                   format: { with: /\A[a-z0-9-]+\z/ }
  validates :invite_token, presence: true, uniqueness: true
  validate :treasurer_is_a_club_admin

  # A club is real (shown in the platform operator views) when its owner is a real account.
  # A demo club, owned by a reserved-domain account, stays out of those views but is still
  # fully usable by anyone who auths in as one of its users. See ReservedDomain.
  scope :real, -> { where(id: Golfer.owner.joins(:account).merge(Account.real).select(:club_id)) }

  def owner
    golfers.find_by(role: :owner)
  end

  # --- Platform superuser aggregates (read-only, used by the operator dashboard). ---
  # These operate over loaded associations so the clubs table can preload the whole tree
  # (golfers + trips + golfer_trips + payments) and stay free of N+1 queries.

  def member_count
    golfers.size
  end

  def trip_count
    trips.size
  end

  # Live trips, computed from loaded trips (mirrors active_trips without a fresh query).
  def active_trip_list
    trips.select { |t| t.active? && !t.completed? }
  end

  # Default (paying) golfers registered across this club's live trips.
  def active_registered_count
    active_trip_list.sum { |t| t.golfer_trips.count { |gt| gt.golfer.default? } }
  end

  def total_signups
    trips.sum { |t| t.golfer_trips.size }
  end

  def projected_revenue
    trips.sum { |t| t.golfer_trips.sum { |gt| gt.cost } }
  end

  def collected_revenue
    trips.sum { |t| t.golfer_trips.sum { |gt| gt.payments.sum { |p| p.amount } } }
  end

  # Committee = the free-riding organizers (owner + admins) who split the real trip cost.
  def committee
    golfers.where(role: [ :owner, :admin ])
  end

  # Derived from the selected treasurer golfer so mailers/pay instructions have a name/email.
  def treasurer_name
    treasurer&.display_name
  end

  def treasurer_email
    treasurer&.email
  end

  # Whether golfers have a way to pay: a treasurer with at least one payment handle. Drives
  # the owner setup checklist and the dashboard pay instructions.
  def payment_details_ready?
    treasurer.present? && (treasurer_venmo.present? || treasurer_paypal.present?)
  end

  # The club can take card payments once it has a connected Stripe account that finished
  # onboarding. Manual Venmo/PayPal stays the default; cards are opt-in per club.
  def stripe_connected?
    stripe_account_id.present? && stripe_charges_enabled?
  end

  # --- Stripe Connect (Accounts v2) ---
  # Thin wrappers around the Stripe v2 API so the controller stays thin and tests can stub
  # these class methods. Standard-style full-dashboard accounts: the connected account bears
  # its own fees and losses (collector "stripe"), so KPC has no liability and takes no fee.

  def self.stripe_client
    Stripe::StripeClient.new(ENV["STRIPE_SECRET_KEY"])
  end

  def self.create_stripe_account
    stripe_client.v2.core.accounts.create(
      dashboard: "full",
      defaults: { responsibilities: { fees_collector: "stripe", losses_collector: "stripe" } },
      identity: { country: "us" },
      configuration: { merchant: {} }
    ).id
  end

  # A hosted onboarding link the owner follows to finish Stripe's KYC for this account.
  def self.stripe_onboarding_link(account_id, return_url:, refresh_url:)
    stripe_client.v2.core.account_links.create(
      account: account_id,
      use_case: { type: "account_onboarding",
                  account_onboarding: { return_url: return_url, refresh_url: refresh_url } }
    ).url
  end

  # Whether onboarding has progressed far enough that the account can accept card payments.
  # v2 accounts don't expose a clean "charges enabled" flag, so we treat an account with no
  # outstanding onboarding requirements as ready; a charge that Stripe still rejects is caught
  # and surfaced gracefully by CardPaymentsController.
  def self.stripe_charges_enabled?(account_id)
    account = stripe_client.v2.core.accounts.retrieve(account_id, include: [ "requirements" ])
    Array(account.requirements&.entries).empty?
  end

  def regenerate_invite_token!
    update!(invite_token: self.class.generate_invite_token)
  end

  def self.generate_invite_token
    SecureRandom.urlsafe_base64(16)
  end

  def to_param
    slug
  end

  private

  def set_slug
    base = name.to_s.parameterize.presence || "club"
    candidate = base
    i = 2
    while Club.exists?(slug: candidate)
      candidate = "#{base}-#{i}"
      i += 1
    end
    self.slug = candidate
  end

  def ensure_invite_token
    self.invite_token ||= self.class.generate_invite_token
  end

  # The treasurer must be an admin or owner of this same club (guards a forged id).
  def treasurer_is_a_club_admin
    return if treasurer.nil?

    unless treasurer.club_id == id && treasurer.admin_or_owner?
      errors.add(:treasurer, "must be an admin of this club")
    end
  end
end
