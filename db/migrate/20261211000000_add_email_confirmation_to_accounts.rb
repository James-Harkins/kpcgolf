class AddEmailConfirmationToAccounts < ActiveRecord::Migration[8.1]
  def up
    add_column :accounts, :confirmed_at, :datetime
    add_column :accounts, :confirmation_digest, :string
    add_column :accounts, :confirmation_sent_at, :datetime
    # Existing accounts are already trusted, so confirm them; no one gets locked out.
    execute "UPDATE accounts SET confirmed_at = created_at WHERE confirmed_at IS NULL"
  end

  def down
    remove_column :accounts, :confirmed_at
    remove_column :accounts, :confirmation_digest
    remove_column :accounts, :confirmation_sent_at
  end
end
