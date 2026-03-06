# frozen_string_literal: true

ActiveAdmin.register Provider do
  menu parent: "Config", priority: 3

  permit_params :name, :slug, :provider_type, :base_url, :api_key, :active

  controller do
    def scoped_collection
      super.includes(:games)
    end
  end

  filter :name
  filter :provider_type
  filter :active

  index do
    id_column
    column :name
    column :provider_type
    column(:base_url) { |p| truncate(p.base_url, length: 40) }
    column(:api_key) { |p| p.api_key.present? ? "***configured***" : tag.span("none", style: "opacity:0.4") }
    column :active do |p|
      status_tag p.active? ? "yes" : "no", class: p.active? ? "ok" : "error"
    end
    column("Games") { |p| p.games.size }
    actions
  end

  show do
    attributes_table do
      row :id
      row :name
      row :slug
      row :provider_type
      row :base_url
      row(:api_key) { |p| p.api_key.present? ? "***configured***" : "none" }
      row :active
      row("Games") { |p| safe_join(p.games.sort_by(&:name).map { |g| link_to(g.name, admin_game_path(g)) }, ", ") }
      row :created_at
      row :updated_at
    end
  end

  form do |f|
    f.inputs do
      f.input :name
      f.input :slug, hint: "Auto-generated from name if blank"
      f.input :provider_type, as: :select, collection: [
        [ "Chess.com API", "chess_com" ],
        [ "Supercell API", "supercell" ]
      ], include_blank: false
      f.input :base_url, hint: "API base URL (e.g. https://api.chess.com)"
      f.input :api_key, as: :string, hint: "API key (encrypted). Leave blank for public APIs.", input_html: { type: "password", autocomplete: "off" }
      f.input :active
    end
    f.actions
  end
end
