# frozen_string_literal: true

ActiveAdmin.register Token do
  menu parent: "Config", priority: 2

  permit_params :code, :name, :symbol, :decimals, :contract_address, :logo_url, :active, :chain_id, :position

  controller do
    def scoped_collection
      super.left_joins(:matches).select("tokens.*, COUNT(matches.id) AS matches_count").group("tokens.id")
    end
  end

  filter :code
  filter :name
  filter :active
  filter :chain_network, as: :select, collection: %w[mainnet sepolia], label: "Network"

  index do
    selectable_column
    id_column
    column :position
    column :code
    column :symbol
    column :name
    column :decimals
    column :active do |t|
      status_tag t.active? ? "Active" : "Inactive", class: t.active? ? "ok" : "error"
    end
    column(:network) { |t| t.chain&.network }
    column :logo do |t|
      if t.logo_url.present?
        image_tag t.logo_url, style: "width: 24px; height: 24px; border-radius: 50%;"
      end
    end
    column("Matches") { |t| t.matches_count.to_i }
    actions
  end

  show do
    attributes_table do
      row :id
      row :code
      row :name
      row :symbol
      row :decimals
      row :contract_address
      row :logo do |t|
        if t.logo_url.present?
          div do
            image_tag t.logo_url, style: "width: 48px; height: 48px; border-radius: 50%;"
          end
        end
      end
      row :logo_url
      row :active
      row(:network) { |t| t.chain&.network }
      row :position
      row :created_at
      row :updated_at
    end

    panel "Recent Matches" do
      table_for resource.matches.order(created_at: :desc).limit(10) do
        column(:id) { |m| link_to m.id, admin_match_path(m) }
        column :status
        column :wager_display
        column :created_at
      end
    end
  end

  form do |f|
    f.inputs do
      f.input :code
      f.input :name
      f.input :symbol
      f.input :decimals
      f.input :contract_address
      f.input :logo_url, hint: "URL to token logo image (e.g. from CoinGecko)"
      f.input :active
      f.input :chain, as: :select, collection: Chain.all.map { |c| ["#{c.name} (#{c.network})", c.id] }
      f.input :position
    end
    f.actions
  end
end
