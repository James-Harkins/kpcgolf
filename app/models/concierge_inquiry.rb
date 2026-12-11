# A "want us to run it?" concierge lead. Persisted so the operator dashboard can list
# near-term revenue leads; each submission is still emailed to the concierge inbox.
class ConciergeInquiry < ApplicationRecord
  # Spam bots inject links into a public form; a real "run our trip" inquiry never has one.
  URL_PATTERN = %r{https?://|www\.}i

  # The pipeline a lead moves through in the operator dashboard. Prefixed so the `new` value
  # can't generate a `.new` scope that shadows ActiveRecord's constructor.
  enum :status, { new: "new", contacted: "contacted", quoted: "quoted", won: "won", lost: "lost" }, prefix: :stage

  # new/contacted/quoted are still being worked; won/lost are closed.
  OPEN_STATUSES = %w[new contacted quoted].freeze

  # Reserved-domain leads are test submissions and stay out of the platform operator views.
  scope :real, -> { where.not("email ~* ?", ReservedDomain::SQL_PATTERN) }

  validates :name, :email, :message, presence: true
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :name, length: { maximum: 100 }
  validates :group_size, length: { maximum: 50 }
  validates :message, length: { maximum: 2000 }
  validates :notes, length: { maximum: 5000 }, allow_blank: true
  validate :no_links

  # Record when a lead entered its current stage: at submission, and on every status change.
  before_save :stamp_status_change, if: -> { new_record? || will_save_change_to_status? }

  def open?
    OPEN_STATUSES.include?(status)
  end

  private

  def stamp_status_change
    self.status_changed_at = Time.current
  end

  def no_links
    return unless [ name, group_size, message ].any? { |field| field.to_s.match?(URL_PATTERN) }

    errors.add(:base, "Links aren't allowed in the form. Please remove them and try again.")
  end
end
