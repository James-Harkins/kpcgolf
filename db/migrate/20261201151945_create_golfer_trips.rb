class CreateGolferTrips < ActiveRecord::Migration[8.1]
  def change
    create_table :golfer_trips do |t|
      t.references :golfer, null: false, foreign_key: true
      t.references :trip, null: false, foreign_key: true
      t.integer :cost, null: false, default: 0
      t.integer :balance, null: false, default: 0
      t.boolean :is_paid, null: false, default: false
      t.boolean :is_full_trip, null: false, default: false
      t.boolean :reserved_all_week, null: false, default: false
      t.datetime :deposit_policy_acknowledged_at

      t.timestamps
    end
    add_index :golfer_trips, [ :golfer_id, :trip_id ], unique: true
  end
end
