# frozen_string_literal: true

ActiveAdmin.register FeatureFlag do
  menu label: "Feature Flags", parent: "Config", priority: 10

  actions :index, :show, :edit, :update

  permit_params :enabled, :description

  controller do
    before_action :require_super_admin!

    def require_super_admin!
      return if current_admin_user&.super_admin?

      redirect_to admin_dashboard_path, alert: "Only super admins can manage feature flags."
    end
  end

  filter :key
  filter :enabled
  filter :updated_at

  index title: "Feature Flags" do
    id_column
    column :key
    column :description
    column :enabled do |flag|
      if flag.enabled?
        status_tag "Enabled", class: "ok"
      else
        status_tag "Disabled", class: "error"
      end
    end
    column :updated_at
    column "Actions" do |flag|
      if flag.enabled?
        button_to "Disable", toggle_admin_feature_flag_path(flag), method: :patch,
          form: { data: { turbo_confirm: "Disable #{flag.key}? This will prevent users from using this feature." } },
          class: "member_link"
      else
        button_to "Enable", toggle_admin_feature_flag_path(flag), method: :patch,
          form: { data: { turbo_confirm: "Enable #{flag.key}?" } },
          class: "member_link"
      end
    end
  end

  show do
    attributes_table do
      row :id
      row :key
      row :description
      row :enabled do |flag|
        flag.enabled? ? status_tag("Enabled", class: "ok") : status_tag("Disabled", class: "error")
      end
      row :created_at
      row :updated_at
    end

    div class: "action_items" do
      if resource.enabled?
        span class: "action_item" do
          button_to "Disable Flag", toggle_admin_feature_flag_path(resource), method: :patch,
            form: { data: { turbo_confirm: "Disable #{resource.key}? This will prevent users from using this feature." } },
            class: "button"
        end
      else
        span class: "action_item" do
          button_to "Enable Flag", toggle_admin_feature_flag_path(resource), method: :patch,
            form: { data: { turbo_confirm: "Enable #{resource.key}?" } },
            class: "button"
        end
      end
    end
  end

  form do |f|
    f.inputs "Feature Flag" do
      f.input :key, input_html: { disabled: true }, hint: "Key cannot be changed"
      f.input :enabled
      f.input :description, hint: "Brief description of what this flag controls"
    end
    f.actions
  end

  member_action :toggle, method: :patch do
    resource.update!(enabled: !resource.enabled?)
    redirect_to admin_feature_flags_path, notice: "#{resource.key} is now #{resource.enabled? ? 'enabled' : 'disabled'}."
  end
end
