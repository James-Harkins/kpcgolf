class NullifyGolferReferencesOnDelete < ActiveRecord::Migration[8.1]
  # A golfer can be a trip captain or the club treasurer. Removing that golfer should
  # nullify those references, not be blocked by the foreign key.
  def up
    change_fk :trips, :captain_a_id, :nullify
    change_fk :trips, :captain_b_id, :nullify
    change_fk :clubs, :treasurer_id, :nullify
  end

  def down
    change_fk :trips, :captain_a_id, :restrict
    change_fk :trips, :captain_b_id, :restrict
    change_fk :clubs, :treasurer_id, :restrict
  end

  private

  def change_fk(table, column, on_delete)
    remove_foreign_key table, column: column
    add_foreign_key table, :golfers, column: column, on_delete: (on_delete == :nullify ? :nullify : nil)
  end
end
