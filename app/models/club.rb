class Club < ApplicationRecord
  has_many :golfers, dependent: :destroy
  has_many :accounts, through: :golfers
  has_many :trips, dependent: :destroy
  has_many :golfer_trips, through: :trips
  has_many :courses, dependent: :destroy

  # The committee member who collects golfer payments; chosen from the club's admins.
  belongs_to :treasurer, class_name: "Golfer", optional: true

  # Trips that are live now: activated and not yet completed. A club can run several
  # concurrently, and each is its own hub on the dashboard.
  def active_trips
    trips.where(active: true, completed: false).order(:starts_on, :id)
  end

  before_validation :set_slug, on: :create
  before_validation :ensure_invite_token, on: :create

  validates :name, presence: true
  validates :slug, presence: true, uniqueness: true,
                   format: { with: /\A[a-z0-9-]+\z/ }
  validates :invite_token, presence: true, uniqueness: true
  validate :treasurer_is_a_club_admin

  def owner
    golfers.find_by(role: :owner)
  end

  # Committee = the free-riding organizers (owner + admins) who split the real trip cost.
  def committee
    golfers.where(role: [ :owner, :admin ])
  end

  # Derived from the selected treasurer golfer so mailers/pay instructions have a name/email.
  def treasurer_name
    treasurer&.display_name
  end

  def treasurer_email
    treasurer&.email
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

  # The treasurer must be an admin or owner of this same club (guards a forged id).
  def treasurer_is_a_club_admin
    return if treasurer.nil?

    unless treasurer.club_id == id && treasurer.admin_or_owner?
      errors.add(:treasurer, "must be an admin of this club")
    end
  end
end
