class CreateHousesBedroomsBeds < ActiveRecord::Migration[8.1]
  def change
    create_table :houses do |t|
      t.references :trip, null: false, foreign_key: true
      t.string :name, null: false
      t.string :address
      t.string :url

      t.timestamps
    end

    create_table :bedrooms do |t|
      t.references :house, null: false, foreign_key: true
      t.string :name, null: false

      t.timestamps
    end

    create_table :beds do |t|
      t.references :bedroom, null: false, foreign_key: true
      t.string :description
      t.integer :capacity, null: false, default: 1
      t.integer :rank, null: false

      t.timestamps
    end
  end
end
