# frozen_string_literal: true

ActiveAdmin.register Game do
  menu parent: "Config", priority: 1

  controller do
    def scoped_collection
      super.includes(:provider)
    end

    def find_resource
      scoped_collection.find_by!(slug: params[:id])
    rescue ActiveRecord::RecordNotFound
      scoped_collection.find(params[:id])
    end
  end

  permit_params :name, :slug, :active, :min_players, :max_players, :rules,
                :provider_id, :api_identifier_label, :api_identifier_hint

  filter :name
  filter :provider
  filter :active
  filter :created_at

  index do
    selectable_column
    id_column
    column :name
    column :slug
    column :active
    column(:provider) { |g| g.provider&.name || tag.span("none", style: "opacity:0.4") }
    column :min_players
    column :max_players
    column("Waiting Matches") { |g| g.matches.where(status: "waiting").count }
    column :created_at
    actions
  end

  show do
    attributes_table do
      row :id
      row :name
      row :slug
      row :active
      row(:provider) { |g| g.provider ? link_to(g.provider.name, admin_provider_path(g.provider)) : "none" }
      row :api_identifier_label
      row :api_identifier_hint
      row :min_players
      row :max_players
      row :rules
      row :created_at
    end

    panel "Recent Matches" do
      table_for resource.matches.includes(:token).order(created_at: :desc).limit(20) do
        column(:id) { |m| link_to m.id, admin_match_path(m) }
        column :status
        column :wager_display
        column :created_at
      end
    end
  end

  form do |f|
    f.inputs do
      f.input :name
      f.input :slug
      f.input :active
      f.input :provider, as: :select, collection: Provider.pluck(:name, :id), include_blank: "None"
      f.input :api_identifier_label, hint: "Label for the in-game name field (e.g. 'Chess.com Username', 'Player Tag')"
      f.input :api_identifier_hint, hint: "Placeholder hint (e.g. 'e.g. hikaru', 'e.g. #ABC123')"
      f.input :min_players
      f.input :max_players
      f.input :rules, as: :text, input_html: { rows: 8 }, hint: "Win/loss conditions shown to players"
    end
    f.actions
  end
end
