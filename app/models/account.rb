class Account < ApplicationRecord
  has_secure_password

  has_many :golfers, dependent: :destroy
  has_many :clubs, through: :golfers

  before_validation :normalize_email, :normalize_names

  validates :first_name, presence: true
  validates :email, presence: true,
                    uniqueness: { case_sensitive: false },
                    format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :password, length: { minimum: 12 }, allow_nil: true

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

  # Password reset: SHA-256 hashed token, 2-hour expiry (ported pattern from ~/kpc Golfer).
  def generate_password_reset!
    token = SecureRandom.urlsafe_base64
    update!(reset_digest: Digest::SHA256.hexdigest(token), reset_sent_at: Time.current)
    token
  end

  def password_reset_valid?(token)
    return false if reset_digest.blank? || reset_sent_at.blank?
    return false if reset_sent_at < 2.hours.ago

    ActiveSupport::SecurityUtils.secure_compare(reset_digest, Digest::SHA256.hexdigest(token))
  end

  def clear_password_reset!
    update!(reset_digest: nil, reset_sent_at: nil)
  end

  private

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
