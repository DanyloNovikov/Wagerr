# frozen_string_literal: true

ActiveAdmin.register OracleTransaction do
  menu priority: 7, label: "Oracle Txs"

  actions :index, :show

  filter :action
  filter :status
  filter :tx_hash
  filter :created_at

  index do
    id_column
    column(:match) { |t| link_to "Match ##{t.match_id}", admin_match_path(t.match) }
    column :action
    column :status do |t|
      status_tag t.status, class: case t.status
                                  when "confirmed" then "ok"
                                  when "failed" then "error"
                                  else "default"
                                  end
    end
    column :tx_hash do |t|
      t.tx_hash ? "#{t.tx_hash[0..15]}..." : "N/A"
    end
    column :created_at
    actions
  end

  show do
    attributes_table do
      row :id
      row(:match) { |t| link_to "Match ##{t.match_id}", admin_match_path(t.match) }
      row(:verification) { |t| t.verification ? link_to("Verification ##{t.verification_id}", admin_verification_path(t.verification)) : "N/A" }
      row :action
      row :status
      row :tx_hash
      row :error_message
      row :payload do |t|
        pre JSON.pretty_generate(t.payload) if t.payload
      end
      row :signature
      row :created_at
    end
  end
end
