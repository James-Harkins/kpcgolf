require "test_helper"

class TripPhotoTest < ActiveSupport::TestCase
  setup do
    @club = Club.create!(name: "Photo Club")
    @owner = Golfer.create!(account: acct("owner"), club: @club, role: :owner)
    @uploader = Golfer.create!(account: acct("chris"), club: @club, role: :default)
    @other = Golfer.create!(account: acct("bobby"), club: @club, role: :default)
    @admin = Golfer.create!(account: acct("paulie"), club: @club, role: :admin)
    @trip = @club.trips.create!(name: "Pebble 2026")
  end

  def acct(local)
    Account.create!(first_name: local.capitalize, email: "#{local}@example.com", password: "longenoughpass1")
  end

  def build_photo
    photo = @trip.trip_photos.new(golfer: @uploader)
    photo.image.attach(io: File.open(Rails.root.join("test/fixtures/files/sample.png")),
                       filename: "sample.png", content_type: "image/png")
    photo
  end

  test "a photo with an allowed image is valid" do
    assert build_photo.valid?
  end

  test "a photo with no image is invalid" do
    photo = @trip.trip_photos.new(golfer: @uploader)
    assert_not photo.valid?
    assert_includes photo.errors[:image], "can't be blank"
  end

  test "a non-image content type is rejected" do
    photo = @trip.trip_photos.new(golfer: @uploader)
    photo.image.attach(io: File.open(Rails.root.join("test/fixtures/files/notanimage.txt")),
                       filename: "notanimage.txt", content_type: "text/plain")
    assert_not photo.valid?
    assert_match(/JPEG, PNG, HEIC, or WebP/, photo.errors[:image].to_sentence)
  end

  test "an oversized image is rejected" do
    photo = build_photo
    photo.image.blob.byte_size = 16.megabytes
    assert_not photo.valid?
    assert_match(/15 MB or smaller/, photo.errors[:image].to_sentence)
  end

  test "a too-long caption is rejected" do
    photo = build_photo
    photo.caption = "x" * 281
    assert_not photo.valid?
  end

  test "deletable_by? allows the uploader and any admin or owner, no one else" do
    photo = build_photo
    photo.save!
    assert photo.deletable_by?(@uploader)
    assert photo.deletable_by?(@admin)
    assert photo.deletable_by?(@owner)
    assert_not photo.deletable_by?(@other)
    assert_not photo.deletable_by?(nil)
  end
end
