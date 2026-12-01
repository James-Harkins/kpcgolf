class Round < ApplicationRecord
  belongs_to :trip
  belongs_to :course, optional: true

  has_many :golfer_rounds, dependent: :destroy

  scope :tournament, -> { where(is_tournament_round: true) }
  scope :non_tournament, -> { where(is_tournament_round: false) }
end
