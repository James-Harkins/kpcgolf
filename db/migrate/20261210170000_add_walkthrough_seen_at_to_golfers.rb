class AddWalkthroughSeenAtToGolfers < ActiveRecord::Migration[8.1]
  def change
    add_column :golfers, :walkthrough_seen_at, :datetime
  end
end
