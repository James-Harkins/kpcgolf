class AddStripeFeeToExpenses < ActiveRecord::Migration[8.1]
  def change
    # Marks the one auto-maintained "Card processing fees" expense per trip, kept in sync with
    # the card fees the club absorbs, so it flows into the committee settlement like any cost.
    add_column :expenses, :stripe_fee, :boolean, default: false, null: false
  end
end
