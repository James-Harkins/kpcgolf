# A non-persisted form object for the "want us to run it?" concierge CTA.
# Submissions are emailed to the concierge inbox, not stored.
class ConciergeInquiry
  include ActiveModel::Model

  attr_accessor :name, :email, :group_size, :message

  validates :name, :email, :message, presence: true
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
end
