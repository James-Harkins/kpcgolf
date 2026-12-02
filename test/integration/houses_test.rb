require "test_helper"

class HousesTest < ActionDispatch::IntegrationTest
  setup do
    @pw = "longenoughpass1"
    @club = Club.create!(name: "Club A")
    @owner_acct = Account.create!(first_name: "Owner", email: "owner@example.com", password: @pw)
    @owner = Golfer.create!(account: @owner_acct, club: @club, role: :owner)
    @admin_acct = Account.create!(first_name: "Admin", email: "admin@example.com", password: @pw)
    @admin = Golfer.create!(account: @admin_acct, club: @club, role: :admin)
    @trip = @club.trips.create!(name: "2026")
  end

  def login(acct)
    post login_path, params: { email: acct.email, password: @pw }
  end

  test "the owner can view the index, new, and edit pages" do
    house = @trip.houses.create!(name: "Main")
    house.bedrooms.create!(name: "Master").beds.create!(description: "King", capacity: 2, rank: 1)
    login(@owner_acct)

    get club_trip_houses_path(@club, @trip)
    assert_response :success
    get new_club_trip_house_path(@club, @trip)
    assert_response :success
    get edit_club_trip_house_path(@club, @trip, house)
    assert_response :success
  end

  test "the owner creates a house with beds" do
    login(@owner_acct)
    assert_difference [ "House.count", "Bedroom.count" ], 1 do
      assert_difference "Bed.count", 2 do
        post club_trip_houses_path(@club, @trip), params: {
          house: { name: "Main", address: "1 Fairway", url: "https://listing" },
          new_beds: {
            "0" => { bedroom_name: "Master", description: "King", capacity: "2", rank: "1" },
            "1" => { bedroom_name: "Master", description: "Twin", capacity: "1", rank: "2" }
          }
        }
      end
    end
    assert_redirected_to club_trip_houses_path(@club, @trip)
    assert_equal 3, @trip.reload.total_bed_spots
  end

  test "duplicate rank is rejected whole" do
    login(@owner_acct)
    assert_no_difference "House.count" do
      post club_trip_houses_path(@club, @trip), params: {
        house: { name: "Main" },
        new_beds: {
          "0" => { bedroom_name: "A", description: "King", capacity: "1", rank: "1" },
          "1" => { bedroom_name: "B", description: "Queen", capacity: "1", rank: "1" }
        }
      }
    end
    assert_redirected_to new_club_trip_house_path(@club, @trip)
  end

  test "editing updates and removes beds" do
    house = @trip.houses.create!(name: "Main")
    bedroom = house.bedrooms.create!(name: "Master")
    keep = bedroom.beds.create!(description: "King", capacity: 1, rank: 1)
    drop = bedroom.beds.create!(description: "Twin", capacity: 1, rank: 2)

    login(@owner_acct)
    patch club_trip_house_path(@club, @trip, house), params: {
      house: { name: "Main House" },
      beds: {
        keep.id.to_s => { bedroom_name: "Master", description: "King", capacity: "2", rank: "1", _destroy: "0" },
        drop.id.to_s => { bedroom_name: "Master", description: "Twin", capacity: "1", rank: "2", _destroy: "1" }
      }
    }
    assert_redirected_to club_trip_houses_path(@club, @trip)
    assert_equal "Main House", house.reload.name
    assert_equal 2, keep.reload.capacity
    assert_not Bed.exists?(drop.id)
  end

  test "a non-owner admin cannot manage houses" do
    login(@admin_acct)
    get club_trip_houses_path(@club, @trip)
    assert_redirected_to club_dashboard_path(@club)

    assert_no_difference "House.count" do
      post club_trip_houses_path(@club, @trip), params: { house: { name: "Sneaky" } }
    end
  end

  test "another club's owner cannot reach this trip's houses" do
    @trip.houses.create!(name: "Main")
    other_club = Club.create!(name: "Club B")
    other_acct = Account.create!(first_name: "Other", email: "other@example.com", password: @pw)
    Golfer.create!(account: other_acct, club: other_club, role: :owner)

    login(other_acct)
    get club_trip_houses_path(@club, @trip)
    assert_response :not_found
  end
end
