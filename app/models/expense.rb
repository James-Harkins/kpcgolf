class Expense < ApplicationRecord
  belongs_to :trip
  belongs_to :golfer

  validates :description, presence: true
  validates :amount, numericality: { greater_than: 0, only_integer: true }
  validate :payer_on_committee

  private

  # The payer must be a committee member (owner/admin) of this trip's club.
  def payer_on_committee
    return if golfer.nil? || trip.nil?

    unless golfer.club_id == trip.club_id && golfer.admin_or_owner?
      errors.add(:golfer, "must be a committee member of this club")
    end
  end
end
