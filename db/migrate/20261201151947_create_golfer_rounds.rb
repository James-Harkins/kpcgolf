class CreateGolferRounds < ActiveRecord::Migration[8.1]
  def change
    create_table :golfer_rounds do |t|
      t.references :golfer, null: false, foreign_key: true
      t.references :round, null: false, foreign_key: true
      t.integer :score

      t.timestamps
    end
    add_index :golfer_rounds, [ :golfer_id, :round_id ], unique: true
  end
end
