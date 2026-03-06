# frozen_string_literal: true

class AddRoleToAdminUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :admin_users, :role, :string, null: false, default: "support"
    add_index :admin_users, :role

    reversible do |dir|
      dir.up { execute "UPDATE admin_users SET role = 'super_admin'" }
    end
  end
end
