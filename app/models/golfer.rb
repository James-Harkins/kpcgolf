class Golfer < ApplicationRecord
  belongs_to :account
  belongs_to :club

  # Per-club role. `owner` replaces the single site admin; `admin` is the club committee.
  enum :role, { default: 0, admin: 1, owner: 2 }

  validates :account_id, uniqueness: { scope: :club_id }

  delegate :email, :name, to: :account

  def admin_or_owner?
    admin? || owner?
  end
end
