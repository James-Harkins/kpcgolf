class AddPipelineToConciergeInquiries < ActiveRecord::Migration[8.1]
  def change
    add_column :concierge_inquiries, :status, :string, null: false, default: "new"
    add_column :concierge_inquiries, :notes, :text
    add_column :concierge_inquiries, :status_changed_at, :datetime

    # Existing leads entered their (new) stage when they were submitted.
    up_only do
      execute "UPDATE concierge_inquiries SET status_changed_at = created_at"
    end
  end
end
