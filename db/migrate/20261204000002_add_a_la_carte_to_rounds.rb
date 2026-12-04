class AddALaCarteToRounds < ActiveRecord::Migration[8.1]
  def change
    add_column :rounds, :a_la_carte, :boolean, null: false, default: false
  end
end
