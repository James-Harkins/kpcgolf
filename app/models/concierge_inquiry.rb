# A "want us to run it?" concierge lead. Persisted so the operator dashboard can list
# near-term revenue leads; each submission is still emailed to the concierge inbox.
class ConciergeInquiry < ApplicationRecord
  validates :name, :email, :message, presence: true
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
end
