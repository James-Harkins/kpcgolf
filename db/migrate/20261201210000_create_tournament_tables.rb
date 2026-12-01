class CreateTournamentTables < ActiveRecord::Migration[8.1]
  def change
    create_table :tournament_assignments do |t|
      t.references :trip, null: false, foreign_key: true
      t.references :golfer, null: false, foreign_key: true
      t.references :round, null: false, foreign_key: true
      t.string :team, null: false
      t.integer :matchup_group, null: false
      t.string :match_type

      t.timestamps
    end
    add_index :tournament_assignments, [ :golfer_id, :trip_id, :round_id ],
              unique: true, name: "index_tournament_assignments_uniqueness"

    create_table :tournament_matchup_results do |t|
      t.references :round, null: false, foreign_key: true
      t.integer :matchup_group, null: false
      t.string :result, null: false

      t.timestamps
    end
    add_index :tournament_matchup_results, [ :round_id, :matchup_group ],
              unique: true, name: "index_matchup_results_uniqueness"

    add_reference :trips, :captain_a, foreign_key: { to_table: :golfers }
    add_reference :trips, :captain_b, foreign_key: { to_table: :golfers }
    add_column :trips, :team_a_name, :string
    add_column :trips, :team_b_name, :string
  end
end
