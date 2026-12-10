class AddPlanningFormatToTrips < ActiveRecord::Migration[8.1]
  def up
    # The trip's cost model, hand-selected by the owner at trip creation (no default, so
    # the choice is always deliberate; see /the-kpc-model). "kpc" = the committee-funded
    # model (default golfers pay nights/rounds, committee settles the rest). "even_split"
    # = everyone owes an equal share. "manual" = the owner sets each golfer's cost by hand.
    add_column :trips, :planning_format, :string

    # even_split only: "budget" = share from a target total set up front (stable for
    # deposits), "live" = share from actual logged expenses / headcount (fluctuates).
    add_column :trips, :even_split_basis, :string

    # even_split + budget basis only: the target total (in cents) the share is divided from.
    add_column :trips, :budget_cents, :integer

    # Every existing trip keeps today's behavior.
    up_only { Trip.reset_column_information; Trip.update_all(planning_format: "kpc") }
  end

  def down
    remove_column :trips, :budget_cents
    remove_column :trips, :even_split_basis
    remove_column :trips, :planning_format
  end
end
