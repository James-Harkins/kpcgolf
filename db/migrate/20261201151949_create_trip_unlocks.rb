class CreateTripUnlocks < ActiveRecord::Migration[8.1]
  def change
    create_table :trip_unlocks do |t|
      t.references :trip, null: false, foreign_key: true
      t.string :feature, null: false
      t.datetime :purchased_at
      t.integer :price_cents

      t.timestamps
    end
    add_index :trip_unlocks, [ :trip_id, :feature ], unique: true
  end
end
