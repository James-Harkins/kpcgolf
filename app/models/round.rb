class Round < ApplicationRecord
  belongs_to :trip
  belongs_to :course, optional: true

  has_many :golfer_rounds, dependent: :destroy
  has_many :tournament_assignments, dependent: :destroy
  has_many :tournament_matchup_results, dependent: :destroy

  scope :tournament, -> { where(is_tournament_round: true) }
  scope :non_tournament, -> { where(is_tournament_round: false) }

  # Belt-and-suspenders against a forged cross-club course_id: a round's course must
  # belong to the same club as its trip.
  validate :course_in_trip_club

  private

  def course_in_trip_club
    return if course.nil? || trip.nil?

    errors.add(:course, "must belong to this club") if course.club_id != trip.club_id
  end
end
