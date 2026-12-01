class Payment < ApplicationRecord
  belongs_to :golfer_trip

  # Signed integer dollars: positive = payment, negative = return/refund.
  validates :amount, presence: true
end
