# frozen_string_literal: true

ActiveAdmin.register Chain do
  menu parent: "Config", label: "Network", priority: 4

  permit_params :name, :network, :chain_id, :rpc_url,
                :escrow_contract_address, :oracle_wallet_address,
                :explorer_url, :active

  filter :network, as: :select, collection: %w[mainnet sepolia]
  filter :active

  index do
    selectable_column
    id_column
    column :name
    column :network
    column :chain_id
    column :active do |c|
      status_tag c.active? ? "Active" : "Inactive", class: c.active? ? "ok" : "error"
    end
    column :escrow_contract_address do |c|
      truncate(c.escrow_contract_address.to_s, length: 20) if c.escrow_contract_address
    end
    column :updated_at
    actions
  end

  show do
    attributes_table do
      row :id
      row :name
      row :network
      row :chain_id
      row :rpc_url
      row :escrow_contract_address
      row :oracle_wallet_address
      row :explorer_url
      row :active
      row :created_at
      row :updated_at
    end
  end

  form do |f|
    f.inputs do
      f.input :name
      f.input :network, as: :select, collection: %w[mainnet sepolia]
      f.input :chain_id, hint: "e.g. SN_SEPOLIA or SN_MAIN"
      f.input :rpc_url, hint: "Full RPC endpoint URL"
      f.input :escrow_contract_address, hint: "Deployed escrow contract address (0x...)"
      f.input :oracle_wallet_address, hint: "Oracle hot wallet address (0x...)"
      f.input :explorer_url, hint: "e.g. https://sepolia.voyager.online"
      f.input :active, hint: "Only one chain can be active at a time"
    end
    f.actions
  end
end
