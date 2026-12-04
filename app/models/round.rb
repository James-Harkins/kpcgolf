class Round < ApplicationRecord
  belongs_to :trip
  belongs_to :course, optional: true

  has_many :golfer_rounds, dependent: :destroy
  has_many :tournament_assignments, dependent: :destroy
  has_many :tournament_matchup_results, dependent: :destroy

  scope :tournament, -> { where(is_tournament_round: true) }
  scope :non_tournament, -> { where(is_tournament_round: false) }

  # An a-la-carte round is played but paid directly to the course, so it never lands on the
  # trip bill: force its cost to 0 and it drops out of every cost sum on its own.
  before_validation :clear_cost_if_a_la_carte

  # Belt-and-suspenders against a forged cross-club course_id: a round's course must
  # belong to the same club as its trip.
  validate :course_in_trip_club

  private

  def clear_cost_if_a_la_carte
    self.cost = 0 if a_la_carte?
  end

  def course_in_trip_club
    return if course.nil? || trip.nil?

    errors.add(:course, "must belong to this club") if course.club_id != trip.club_id
  end
end
