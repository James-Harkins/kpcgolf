class TripPhoto < ApplicationRecord
  belongs_to :trip
  belongs_to :golfer

  has_one_attached :image

  # Common phone and web formats. HEIC is accepted and converted to a web format for display.
  ALLOWED_TYPES = %w[image/jpeg image/png image/heic image/heif image/webp].freeze
  MAX_BYTES = 15.megabytes

  validates :image, presence: true
  validates :caption, length: { maximum: 280 }
  validate :image_is_an_allowed_type
  validate :image_within_size_limit

  scope :newest_first, -> { order(created_at: :desc) }

  # A square thumbnail for the gallery grid, converted to JPEG so HEIC uploads display anywhere.
  def thumbnail
    image.variant(resize_to_fill: [ 600, 600 ], format: :jpeg, saver: { quality: 80 })
  end

  # A large but bounded version for the full view, also web-safe for HEIC.
  def display
    image.variant(resize_to_limit: [ 1600, 1600 ], format: :jpeg, saver: { quality: 85 })
  end

  # Who may remove this photo: the uploader or any club admin/owner.
  def deletable_by?(golfer)
    return false if golfer.nil?

    golfer_id == golfer.id || golfer.admin_or_owner?
  end

  private

  def image_is_an_allowed_type
    return unless image.attached?
    return if ALLOWED_TYPES.include?(image.blob.content_type)

    errors.add(:image, "must be a JPEG, PNG, HEIC, or WebP image")
  end

  def image_within_size_limit
    return unless image.attached?
    return if image.blob.byte_size.to_i <= MAX_BYTES

    errors.add(:image, "must be 15 MB or smaller")
  end
end
