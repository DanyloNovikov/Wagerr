# frozen_string_literal: true

class CreateSupportTickets < ActiveRecord::Migration[8.1]
  def change
    create_table :support_tickets do |t|
      t.references :user, null: false, foreign_key: true
      t.references :match, foreign_key: true
      t.string :subject, null: false
      t.string :status, null: false, default: "open"

      t.timestamps null: false
    end

    add_index :support_tickets, :status
    add_index :support_tickets, :user_id,
              unique: true,
              where: "status IN ('open', 'in_progress')",
              name: "index_support_tickets_one_active_per_user"

    add_check_constraint :support_tickets,
      "status IN ('open', 'in_progress', 'resolved', 'closed')",
      name: "chk_support_tickets_status"
  end
end
