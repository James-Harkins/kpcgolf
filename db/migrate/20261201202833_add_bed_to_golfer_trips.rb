class AddBedToGolferTrips < ActiveRecord::Migration[8.1]
  def change
    # Nullable: a golfer_trip may have no bed yet, and a destroyed bed nullifies it.
    add_reference :golfer_trips, :bed, null: true, foreign_key: true
  end
end
