class Account < ApplicationRecord
  has_secure_password

  has_many :golfers, dependent: :destroy
  has_many :clubs, through: :golfers

  before_validation :normalize_email, :normalize_names
  before_create :default_to_confirmed

  validates :first_name, presence: true
  validates :email, presence: true,
                    uniqueness: { case_sensitive: false },
                    format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :password, length: { minimum: 12 }, allow_nil: true

  # Accounts on a reserved test domain (the demo data) stay out of the platform operator
  # views; everyone else is real, list-building traffic. See ReservedDomain.
  scope :real, -> { where.not("email ~* ?", ReservedDomain::SQL_PATTERN) }
  scope :test_data, -> { where("email ~* ?", ReservedDomain::SQL_PATTERN) }

  # --- Platform-broadcast audiences (operator-only, cross-tenant) ---
  # Deduped by person: a `where(id: ...)` subquery collapses a multi-club account to one row,
  # so an "everyone" blast emails them once. Every audience is .real on both sides (the account
  # and the club) so reserved-domain demo data never receives a broadcast. See ReservedDomain.

  # Every real account that belongs to at least one real club: the whole-list audience.
  scope :in_real_clubs, -> { real.where(id: Golfer.in_real_clubs.select(:account_id)) }

  # Real accounts holding one of the given roles in at least one real club.
  scope :with_real_club_role, ->(roles) {
    real.where(id: Golfer.in_real_clubs.where(role: roles).select(:account_id))
  }

  # Real accounts that are members of one specific club.
  scope :in_club, ->(club) { real.where(id: club.golfers.select(:account_id)) }

  def test_account?
    ReservedDomain.reserved?(email)
  end

  # Identity is global, so the full name is derived from the two parts.
  def name
    [ first_name, last_name ].compact_blank.join(" ")
  end

  # The platform-operator allowlist (James's superuser dashboard). Env-driven, NOT a club
  # role, so it lives on the global identity rather than per-club Golfer.
  def self.platform_admin_emails
    ENV.fetch("PLATFORM_ADMIN_EMAILS", "").split(",").map { |e| e.strip.downcase }.reject(&:blank?)
  end

  def platform_admin?
    self.class.platform_admin_emails.include?(email.to_s.downcase)
  end

  # How long a password-reset link stays valid. Configurable (and defaulted long) because
  # slow external delivery, a young sending domain throttled by Outlook/Microsoft for
  # example, can push a message past a short window and leave the newest link dead on arrival.
  def self.password_reset_window
    ENV.fetch("PASSWORD_RESET_WINDOW_HOURS", "24").to_i.hours
  end

  # Password reset: SHA-256 hashed token (ported pattern from ~/kpc Golfer).
  def generate_password_reset!
    token = SecureRandom.urlsafe_base64
    update!(reset_digest: Digest::SHA256.hexdigest(token), reset_sent_at: Time.current)
    token
  end

  def password_reset_valid?(token)
    return false if reset_digest.blank? || reset_sent_at.blank?
    return false if reset_sent_at < self.class.password_reset_window.ago

    ActiveSupport::SecurityUtils.secure_compare(reset_digest, Digest::SHA256.hexdigest(token))
  end

  def clear_password_reset!
    update!(reset_digest: nil, reset_sent_at: nil)
  end

  # --- Email confirmation ---
  # Accounts are confirmed by default (owner-added golfers, seeds, console), so only the
  # self-signup funnels (start a club, join by invite) create a pending account by setting
  # `requires_confirmation` before save. An unconfirmed account can't sign in until it clicks
  # the emailed link, which stops bots with disposable addresses from getting a usable login.
  scope :confirmed, -> { where.not(confirmed_at: nil) }

  attr_accessor :requires_confirmation

  def self.confirmation_window
    ENV.fetch("CONFIRMATION_WINDOW_HOURS", "168").to_i.hours
  end

  def confirmed?
    confirmed_at.present?
  end

  def generate_confirmation!
    token = SecureRandom.urlsafe_base64
    update!(confirmation_digest: Digest::SHA256.hexdigest(token), confirmation_sent_at: Time.current)
    token
  end

  def confirmation_valid?(token)
    return false if confirmation_digest.blank? || confirmation_sent_at.blank?
    return false if confirmation_sent_at < self.class.confirmation_window.ago

    ActiveSupport::SecurityUtils.secure_compare(confirmation_digest, Digest::SHA256.hexdigest(token))
  end

  def confirm!
    update!(confirmed_at: Time.current, confirmation_digest: nil, confirmation_sent_at: nil)
  end

  private

  # Everything but a self-signup account is trusted and confirmed on creation.
  def default_to_confirmed
    self.confirmed_at ||= Time.current unless requires_confirmation
  end

  def normalize_email
    self.email = email.to_s.downcase.strip
  end

  # Strip stray whitespace and title-case the parts, so "james " saves as "James".
  # Oddball casings like McDonald or O'Brien won't come out perfectly; that's accepted.
  def normalize_names
    self.first_name = first_name.to_s.strip.titleize.presence
    self.last_name = last_name.to_s.strip.titleize.presence
  end
end
