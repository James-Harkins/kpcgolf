class RemoveRegistrationOpenFromTrips < ActiveRecord::Migration[8.1]
  def change
    remove_column :trips, :registration_open, :boolean, default: false, null: false
  end
end
