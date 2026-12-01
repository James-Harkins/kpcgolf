class CreateExpenses < ActiveRecord::Migration[8.1]
  def change
    create_table :expenses do |t|
      t.references :trip, null: false, foreign_key: true
      t.references :golfer, null: false, foreign_key: true
      t.string :description, null: false
      t.integer :amount, null: false, default: 0

      t.timestamps
    end
  end
end
