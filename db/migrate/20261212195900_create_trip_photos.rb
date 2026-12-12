class CreateTripPhotos < ActiveRecord::Migration[8.1]
  def change
    create_table :trip_photos do |t|
      t.references :trip, null: false, foreign_key: true
      t.references :golfer, null: false, foreign_key: true
      t.string :caption

      t.timestamps
    end
  end
end
