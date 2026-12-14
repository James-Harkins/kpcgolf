require "test_helper"

# Per-trip photo gallery: visible and uploadable only to golfers signed up for the trip, and
# only from the trip's start date on; the uploader or an admin/owner deletes. Club-scoped.
class TripPhotosTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "North Jersey")
    @owner = Golfer.create!(account: acct("tony"), club: @club, role: :owner)
    @admin = Golfer.create!(account: acct("paulie"), club: @club, role: :admin)
    @uploader = Golfer.create!(account: acct("chris"), club: @club, role: :default)
    @nonmember_of_trip = Golfer.create!(account: acct("bobby"), club: @club, role: :default)

    # Already under way, so photos are open (gated to on/after the start date).
    @trip = @club.trips.create!(name: "Pebble 2026", active: true, starts_on: Date.current - 1)
    GolferTrip.create!(golfer: @uploader, trip: @trip, cost: 100)
    @admin_gt = GolferTrip.create!(golfer: @admin, trip: @trip, cost: 0)
    # @nonmember_of_trip has NO golfer_trip for @trip.
  end

  def acct(local)
    Account.create!(first_name: local.capitalize, email: "#{local}@example.com", password: @pw)
  end

  def login(golfer)
    post login_path, params: { email: golfer.account.email, password: @pw }
  end

  def png
    fixture_file_upload("sample.png", "image/png")
  end

  def seed_photo(golfer: @uploader, caption: "On the tee")
    photo = @trip.trip_photos.new(golfer: golfer, caption: caption)
    photo.image.attach(io: File.open(Rails.root.join("test/fixtures/files/sample.png")),
                       filename: "sample.png", content_type: "image/png")
    photo.save!
    photo
  end

  test "a registered member can upload a photo" do
    login(@uploader)
    assert_difference "TripPhoto.count", 1 do
      post club_trip_photos_path(@club, @trip), params: { trip_photo: { image: png, caption: "Great shot" } }
    end
    assert_redirected_to club_trip_photos_path(@club, @trip)
    photo = TripPhoto.order(:id).last
    assert_equal @uploader, photo.golfer
    assert_equal "Great shot", photo.caption
    assert photo.image.attached?
  end

  test "a member not registered for the trip cannot upload" do
    login(@nonmember_of_trip)
    assert_no_difference "TripPhoto.count" do
      post club_trip_photos_path(@club, @trip), params: { trip_photo: { image: png } }
    end
    assert_redirected_to club_dashboard_path(@club)
    assert_match(/Sign up for Pebble 2026 to see its photos/, flash[:alert])
  end

  test "photos cannot be uploaded before the trip starts" do
    future = @club.trips.create!(name: "Augusta 2027", active: true, starts_on: Date.current + 30)
    GolferTrip.create!(golfer: @uploader, trip: future, cost: 100)
    login(@uploader)
    assert_no_difference "TripPhoto.count" do
      post club_trip_photos_path(@club, future), params: { trip_photo: { image: png } }
    end
    assert_redirected_to club_dashboard_path(@club)
    assert_match(/open once the trip starts/, flash[:alert])
  end

  test "a bad file type is rejected with an error" do
    login(@uploader)
    assert_no_difference "TripPhoto.count" do
      post club_trip_photos_path(@club, @trip),
           params: { trip_photo: { image: fixture_file_upload("notanimage.txt", "text/plain") } }
    end
    assert_match(/JPEG, PNG, HEIC, or WebP/, flash[:alert])
  end

  test "a signed-up member can view the gallery once the trip has started" do
    seed_photo(caption: "Clubhouse")
    login(@uploader)
    get club_trip_photos_path(@club, @trip)
    assert_response :success
    assert_match "Clubhouse", response.body
    assert_select "input[type=file]" # signed-up members can upload here
  end

  test "a member who did not sign up cannot view the gallery" do
    seed_photo(caption: "Clubhouse")
    login(@nonmember_of_trip)
    get club_trip_photos_path(@club, @trip)
    assert_redirected_to club_dashboard_path(@club)
    assert_match(/Sign up for Pebble 2026 to see its photos/, flash[:alert])
  end

  test "the gallery is not viewable before the trip starts" do
    future = @club.trips.create!(name: "Augusta 2027", active: true, starts_on: Date.current + 30)
    GolferTrip.create!(golfer: @uploader, trip: future, cost: 100)
    login(@uploader)
    get club_trip_photos_path(@club, future)
    assert_redirected_to club_dashboard_path(@club)
    assert_match(/open once the trip starts/, flash[:alert])
  end

  test "the uploader can delete their own photo" do
    photo = seed_photo
    login(@uploader)
    assert_difference "TripPhoto.count", -1 do
      delete club_trip_photo_path(@club, @trip, photo)
    end
    assert_redirected_to club_trip_photos_path(@club, @trip)
  end

  test "an admin can delete someone else's photo" do
    photo = seed_photo(golfer: @uploader)
    login(@admin)
    assert_difference "TripPhoto.count", -1 do
      delete club_trip_photo_path(@club, @trip, photo)
    end
  end

  test "a non-uploader non-admin cannot delete a photo" do
    photo = seed_photo(golfer: @uploader)
    login(@nonmember_of_trip)
    assert_no_difference "TripPhoto.count" do
      delete club_trip_photo_path(@club, @trip, photo)
    end
    assert_match(/only delete photos you uploaded/, flash[:alert])
  end

  test "another club's trip gallery is a 404" do
    other_club = Club.create!(name: "Brooklyn")
    Golfer.create!(account: acct("johnny"), club: other_club, role: :owner)
    stranger_trip = other_club.trips.create!(name: "Shinnecock")
    login(@uploader)
    get club_trip_photos_path(@club, stranger_trip.id)
    assert_response :not_found
  end

  test "the dashboard links to the trip gallery" do
    login(@uploader)
    get club_dashboard_path(@club)
    assert_select "a[href=?]", club_trip_photos_path(@club, @trip), text: /Trip photos/
  end
end
