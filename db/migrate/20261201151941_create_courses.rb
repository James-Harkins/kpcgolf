class CreateCourses < ActiveRecord::Migration[8.1]
  def change
    create_table :courses do |t|
      t.references :club, null: false, foreign_key: true
      t.string :name, null: false
      t.string :address

      t.timestamps
    end
  end
end
