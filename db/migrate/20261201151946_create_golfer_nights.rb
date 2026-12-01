class CreateGolferNights < ActiveRecord::Migration[8.1]
  def change
    create_table :golfer_nights do |t|
      t.references :golfer, null: false, foreign_key: true
      t.references :night, null: false, foreign_key: true

      t.timestamps
    end
    add_index :golfer_nights, [ :golfer_id, :night_id ], unique: true
  end
end
