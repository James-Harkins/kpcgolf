class AddCostAdjustmentToGolferTrips < ActiveRecord::Migration[8.1]
  def change
    add_column :golfer_trips, :cost_adjustment, :integer, default: 0, null: false
    add_column :golfer_trips, :adjustment_note, :string
  end
end
