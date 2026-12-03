class AddFirstNightFreeToTrips < ActiveRecord::Migration[8.1]
  def change
    # Default true preserves the existing behavior (full-timers get their first night comped);
    # organizers can turn the incentive off per trip.
    add_column :trips, :first_night_free, :boolean, default: true, null: false
  end
end
