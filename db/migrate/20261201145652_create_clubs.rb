class CreateClubs < ActiveRecord::Migration[7.2]
  def change
    create_table :clubs do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.string :invite_token, null: false
      t.string :treasurer_name
      t.string :treasurer_venmo
      t.string :treasurer_paypal
      t.string :treasurer_email

      t.timestamps
    end
    add_index :clubs, :slug, unique: true
    add_index :clubs, :invite_token, unique: true
  end
end
