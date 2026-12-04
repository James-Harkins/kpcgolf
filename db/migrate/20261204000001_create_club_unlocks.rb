class CreateClubUnlocks < ActiveRecord::Migration[8.1]
  def change
    create_table :club_unlocks do |t|
      t.references :club, null: false, foreign_key: true
      t.string :feature, null: false
      t.boolean :comped, null: false, default: false
      t.integer :price_cents, null: false, default: 0
      t.datetime :purchased_at
      t.references :purchased_by, foreign_key: { to_table: :golfers, on_delete: :nullify }
      t.string :stripe_checkout_session_id
      t.timestamps
    end

    add_index :club_unlocks, [ :club_id, :feature ], unique: true
  end
end
