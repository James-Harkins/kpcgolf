class CreatePayments < ActiveRecord::Migration[8.1]
  def change
    create_table :payments do |t|
      t.references :golfer_trip, null: false, foreign_key: true
      t.integer :amount, null: false

      t.timestamps
    end
  end
end
