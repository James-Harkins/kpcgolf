class Expense < ApplicationRecord
  belongs_to :trip
  belongs_to :golfer

  validates :description, presence: true
  validates :amount, numericality: { greater_than: 0, only_integer: true }
  validate :payer_may_front

  private

  # Who's allowed to front an expense. On a KPC/manual trip only the committee (owner/admin)
  # fronts, since the committee settles the net; on an even_split trip the cost is shared
  # club-wide, so anyone registered for the trip can front and be reimbursed in the settlement.
  def payer_may_front
    return if golfer.nil? || trip.nil?
    return errors.add(:golfer, "must belong to this club") unless golfer.club_id == trip.club_id

    if trip.even_split?
      errors.add(:golfer, "must be registered for this trip") unless trip.golfer_trips.exists?(golfer_id: golfer.id)
    elsif !golfer.admin_or_owner?
      errors.add(:golfer, "must be a committee member of this club")
    end
  end
end
