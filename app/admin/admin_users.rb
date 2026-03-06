# frozen_string_literal: true

ActiveAdmin.register AdminUser do
  menu parent: "Config", priority: 5
  permit_params :email, :password, :password_confirmation, :role

  index do
    selectable_column
    id_column
    column :email
    column :role do |u|
      status_tag u.role, class: u.super_admin? ? "ok" : "default"
    end
    column :current_sign_in_at
    column :sign_in_count
    column :created_at
    actions
  end

  filter :email
  filter :role, as: :select, collection: AdminUser.roles.keys.map { |r| [ r.humanize, r ] }
  filter :current_sign_in_at
  filter :sign_in_count
  filter :created_at

  form do |f|
    f.inputs do
      f.input :email
      f.input :password
      f.input :password_confirmation
      f.input :role, as: :select,
                     collection: AdminUser.roles.keys.map { |r| [ r.humanize, r ] },
                     include_blank: false
    end
    f.actions
  end
end
