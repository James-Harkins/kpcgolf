class CreateConciergeInquiries < ActiveRecord::Migration[8.1]
  def change
    create_table :concierge_inquiries do |t|
      t.string :name, null: false
      t.string :email, null: false
      t.string :group_size
      t.text :message, null: false

      t.timestamps
    end
  end
end
