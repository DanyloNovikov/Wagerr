# frozen_string_literal: true

class CreateSupportMessages < ActiveRecord::Migration[8.1]
  def change
    create_table :support_messages do |t|
      t.references :support_ticket, null: false, foreign_key: true
      t.string :sender_type, null: false
      t.bigint :sender_id, null: false
      t.text :body, null: false

      t.datetime :created_at, null: false
    end

    add_index :support_messages, [ :sender_type, :sender_id ]
    add_index :support_messages, [ :support_ticket_id, :created_at ]

    add_check_constraint :support_messages,
      "sender_type IN ('User', 'AdminUser')",
      name: "chk_support_messages_sender_type"

    add_check_constraint :support_messages,
      "length(trim(body)) > 0",
      name: "chk_support_messages_body_not_blank"
  end
end
