class CreateTrips < ActiveRecord::Migration[8.1]
  def change
    create_table :trips do |t|
      t.references :club, null: false, foreign_key: true
      t.string :name, null: false
      t.date :starts_on
      t.boolean :completed, null: false, default: false
      t.boolean :registration_open, null: false, default: false
      t.date :deposit_due_date
      t.boolean :active, null: false, default: false

      t.timestamps
    end
    add_index :trips, [ :club_id, :active ]
  end
end
