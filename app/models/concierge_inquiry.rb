# A "want us to run it?" concierge lead. Persisted so the operator dashboard can list
# near-term revenue leads; each submission is still emailed to the concierge inbox.
class ConciergeInquiry < ApplicationRecord
  # Spam bots inject links into a public form; a real "run our trip" inquiry never has one.
  URL_PATTERN = %r{https?://|www\.}i

  # Reserved-domain leads are test submissions and stay out of the platform operator views.
  scope :real, -> { where.not("email ~* ?", ReservedDomain::SQL_PATTERN) }

  validates :name, :email, :message, presence: true
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :name, length: { maximum: 100 }
  validates :group_size, length: { maximum: 50 }
  validates :message, length: { maximum: 2000 }
  validate :no_links

  private

  def no_links
    return unless [ name, group_size, message ].any? { |field| field.to_s.match?(URL_PATTERN) }

    errors.add(:base, "Links aren't allowed in the form. Please remove them and try again.")
  end
end
