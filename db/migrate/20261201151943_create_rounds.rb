class CreateRounds < ActiveRecord::Migration[8.1]
  def change
    create_table :rounds do |t|
      t.references :trip, null: false, foreign_key: true
      t.references :course, null: true, foreign_key: true
      t.date :plays_on
      t.integer :cost, null: false, default: 0
      t.string :tee_time
      t.boolean :is_tournament_round, null: false, default: false

      t.timestamps
    end
  end
end
