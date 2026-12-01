class Night < ApplicationRecord
  belongs_to :trip

  has_many :golfer_nights, dependent: :destroy
end
