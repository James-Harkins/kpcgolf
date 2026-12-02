class AddRegionToCourses < ActiveRecord::Migration[8.1]
  def change
    add_column :courses, :region, :string
  end
end
