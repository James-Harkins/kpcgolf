class AddTreasurerToTrips < ActiveRecord::Migration[8.1]
  def change
    add_reference :trips, :treasurer, foreign_key: { to_table: :golfers, on_delete: :nullify }
  end
end
