class CreateTripFinancialSummaries < ActiveRecord::Migration[8.1]
  def change
    create_table :trip_financial_summaries do |t|
      t.references :trip, null: false, foreign_key: true, index: { unique: true }
      t.integer :total_revenue, null: false, default: 0
      t.integer :total_expenses, null: false, default: 0
      t.integer :net, null: false, default: 0
      t.integer :committee_count, null: false, default: 0
      t.integer :man_nights, null: false, default: 0
      t.integer :registered_count, null: false, default: 0
      t.integer :attendee_count, null: false, default: 0

      t.timestamps
    end
  end
end
