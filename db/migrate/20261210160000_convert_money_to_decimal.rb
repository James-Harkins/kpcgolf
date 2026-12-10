class ConvertMoneyToDecimal < ActiveRecord::Migration[8.1]
  # Operational money moves from integer whole-dollars to decimal(10,2) dollars so the app can
  # carry cents (card charges are genuinely $X.XX now that the app is a public-facing product).
  # The value is a numeric identity (300 -> 300.00), so every headline figure is unchanged.
  # The even_split budget is operational money too, so it folds out of its cents column into the
  # same decimal-dollars representation, resolving the budget_cents/whole-dollars mismatch. The
  # Stripe unlock price_cents columns stay in cents; they are a self-contained Stripe adapter.

  # column => [default, null] so the type change preserves each column's existing attributes
  # (payments.amount keeps no default: the sign is always set explicitly).
  DOLLAR_COLUMNS = {
    golfer_trips: { cost: [ 0, false ], balance: [ 0, false ], cost_adjustment: [ 0, false ] },
    payments: { amount: [ nil, false ] },
    expenses: { amount: [ 0, false ] },
    nights: { cost: [ 0, false ] },
    rounds: { cost: [ 0, false ] },
    trip_financial_summaries: { total_revenue: [ 0, false ], total_expenses: [ 0, false ], net: [ 0, false ] }
  }.freeze

  def up
    DOLLAR_COLUMNS.each do |table, columns|
      columns.each do |column, (default, null)|
        change_column table, column, :decimal, precision: 10, scale: 2, default: default, null: null
      end
    end

    add_column :trips, :budget, :decimal, precision: 10, scale: 2
    execute "UPDATE trips SET budget = budget_cents / 100.0 WHERE budget_cents IS NOT NULL"
    remove_column :trips, :budget_cents
  end

  def down
    add_column :trips, :budget_cents, :integer
    execute "UPDATE trips SET budget_cents = (budget * 100)::integer WHERE budget IS NOT NULL"
    remove_column :trips, :budget

    DOLLAR_COLUMNS.each do |table, columns|
      columns.each do |column, (default, null)|
        change_column table, column, :integer, default: default, null: null
      end
    end
  end
end
