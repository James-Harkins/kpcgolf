class Payment < ApplicationRecord
  belongs_to :golfer_trip

  # Signed decimal dollars: positive = payment, negative = return/refund.
  validates :amount, presence: true

  # Payments made in-app by card (via a Stripe Checkout session), vs manual Venmo/PayPal.
  scope :by_card, -> { where.not(stripe_checkout_session_id: nil) }

  def card?
    stripe_checkout_session_id.present?
  end
end
