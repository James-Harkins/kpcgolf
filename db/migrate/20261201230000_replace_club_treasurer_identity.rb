class ReplaceClubTreasurerIdentity < ActiveRecord::Migration[8.1]
  def change
    add_reference :clubs, :treasurer, foreign_key: { to_table: :golfers }
    remove_column :clubs, :treasurer_name, :string
    remove_column :clubs, :treasurer_email, :string
  end
end
