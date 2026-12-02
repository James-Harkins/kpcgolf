class SplitAccountName < ActiveRecord::Migration[8.1]
  def up
    add_column :accounts, :first_name, :string
    add_column :accounts, :last_name, :string

    # Backfill from the single name column: first token is the first name, the rest is
    # the last name. Raw SQL so the backfill doesn't depend on the (changing) model.
    execute <<~SQL.squish
      UPDATE accounts SET
        first_name = split_part(btrim(name), ' ', 1),
        last_name = NULLIF(btrim(substr(btrim(name), length(split_part(btrim(name), ' ', 1)) + 1)), '')
    SQL

    change_column_null :accounts, :first_name, false
    remove_column :accounts, :name
  end

  def down
    add_column :accounts, :name, :string
    execute <<~SQL.squish
      UPDATE accounts SET name = btrim(concat_ws(' ', first_name, last_name))
    SQL
    change_column_null :accounts, :name, false
    remove_column :accounts, :first_name
    remove_column :accounts, :last_name
  end
end
