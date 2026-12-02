class AddSettledToTrips < ActiveRecord::Migration[8.1]
  def change
    add_column :trips, :settled, :boolean, default: false, null: false
  end
end
