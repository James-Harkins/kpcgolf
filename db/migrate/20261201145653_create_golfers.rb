class CreateGolfers < ActiveRecord::Migration[7.2]
  def change
    create_table :golfers do |t|
      t.references :account, null: false, foreign_key: true
      t.references :club, null: false, foreign_key: true
      t.integer :role, null: false, default: 0
      t.string :nickname
      t.string :t_shirt_size

      t.timestamps
    end
    add_index :golfers, [ :account_id, :club_id ], unique: true
  end
end
