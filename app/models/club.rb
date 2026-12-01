class Club < ApplicationRecord
  has_many :golfers, dependent: :destroy
  has_many :accounts, through: :golfers
  has_many :trips, dependent: :destroy
  has_many :golfer_trips, through: :trips
  has_many :courses, dependent: :destroy

  def active_trip
    trips.find_by(active: true)
  end

  before_validation :set_slug, on: :create
  before_validation :ensure_invite_token, on: :create

  validates :name, presence: true
  validates :slug, presence: true, uniqueness: true,
                   format: { with: /\A[a-z0-9-]+\z/ }
  validates :invite_token, presence: true, uniqueness: true

  def owner
    golfers.find_by(role: :owner)
  end

  def regenerate_invite_token!
    update!(invite_token: self.class.generate_invite_token)
  end

  def self.generate_invite_token
    SecureRandom.urlsafe_base64(16)
  end

  def to_param
    slug
  end

  private

  def set_slug
    base = name.to_s.parameterize.presence || "club"
    candidate = base
    i = 2
    while Club.exists?(slug: candidate)
      candidate = "#{base}-#{i}"
      i += 1
    end
    self.slug = candidate
  end

  def ensure_invite_token
    self.invite_token ||= self.class.generate_invite_token
  end
end
