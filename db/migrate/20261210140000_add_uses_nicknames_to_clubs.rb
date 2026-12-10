class AddUsesNicknamesToClubs < ActiveRecord::Migration[8.1]
  def change
    add_column :clubs, :uses_nicknames, :boolean, default: true, null: false
  end
end
