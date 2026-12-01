class CreateNights < ActiveRecord::Migration[8.1]
  def change
    create_table :nights do |t|
      t.references :trip, null: false, foreign_key: true
      t.date :stay_on
      t.integer :cost, null: false, default: 0

      t.timestamps
    end
  end
end
