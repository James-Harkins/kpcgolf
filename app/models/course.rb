class Course < ApplicationRecord
  belongs_to :club

  has_many :rounds, dependent: :nullify

  validates :name, presence: true
end
