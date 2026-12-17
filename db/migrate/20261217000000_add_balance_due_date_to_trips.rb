class AddBalanceDueDateToTrips < ActiveRecord::Migration[8.1]
  def change
    add_column :trips, :balance_due_date, :date
  end
end
