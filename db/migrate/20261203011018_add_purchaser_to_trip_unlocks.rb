class AddPurchaserToTripUnlocks < ActiveRecord::Migration[8.1]
  def change
    # Who bought (or comped) the unlock. Scopes the sale to the acting admin; Stripe (step 4)
    # sets this from the Checkout session. Nullify so revoking that golfer doesn't block.
    add_reference :trip_unlocks, :purchased_by, foreign_key: { to_table: :golfers, on_delete: :nullify }

    # True when an admin comped the unlock while billing is off; false for a real purchase.
    add_column :trip_unlocks, :comped, :boolean, default: false, null: false
  end
end
