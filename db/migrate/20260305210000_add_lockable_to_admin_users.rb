# frozen_string_literal: true

class AddLockableToAdminUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :admin_users, :failed_attempts, :integer, default: 0, null: false
    add_column :admin_users, :locked_at, :datetime
    add_column :admin_users, :unlock_token, :string

    add_index :admin_users, :unlock_token, unique: true
  end
end
