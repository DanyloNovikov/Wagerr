# frozen_string_literal: true

ActiveAdmin.register OracleTransaction do
  menu priority: 7, label: "Oracle Txs"

  actions :index, :show

  controller do
    def scoped_collection
      super.includes(:match, :verification)
    end
  end

  scope :all
  scope("Pending") { |s| s.where(status: "pending") }
  scope("Confirmed") { |s| s.where(status: "confirmed") }
  scope("Failed") { |s| s.where(status: "failed") }

  filter :action
  filter :status, as: :select, collection: %w[pending confirmed failed]
  filter :tx_hash
  filter :created_at

  # ── P2: Retry failed oracle transactions ──
  member_action :retry_transaction, method: :put do
    authorize! :retry_transaction, resource
    unless resource.status == "failed"
      redirect_to admin_oracle_transaction_path(resource), alert: "Can only retry failed transactions"
      return
    end

    if resource.action == "settle"
      OracleSettlementJob.perform_later(resource.match_id)
    elsif resource.action == "refund"
      OracleRefundJob.perform_later(resource.match_id)
    end

    redirect_to admin_oracle_transaction_path(resource), notice: "Retry job enqueued for match ##{resource.match_id}"
  end

  action_item :retry, only: :show, if: -> { resource.status == "failed" && can?(:retry_transaction, resource) } do
    link_to "Retry", retry_transaction_admin_oracle_transaction_path(resource), method: :put,
      data: { confirm: "Re-enqueue #{resource.action} job for match ##{resource.match_id}?" }
  end

  index do
    id_column
    column(:match) { |t| link_to "Match ##{t.match_id}", admin_match_path(t.match_id) }
    column :action
    column :status do |t|
      status_tag t.status, class: case t.status
                                  when "confirmed" then "ok"
                                  when "failed" then "error"
                                  else "default"
                                  end
    end
    column :tx_hash do |t|
      chain = Chain.current
      if t.tx_hash.present? && chain&.explorer_url.present?
        link_to "#{t.tx_hash[0..15]}...", "#{chain.explorer_url}/tx/#{t.tx_hash}", target: "_blank", rel: "noopener"
      elsif t.tx_hash.present?
        "#{t.tx_hash[0..15]}..."
      else
        "N/A"
      end
    end
    column :created_at
    actions
  end

  show do
    chain = Chain.current

    attributes_table do
      row :id
      row(:match) { |t| link_to "Match ##{t.match_id}", admin_match_path(t.match_id) }
      row(:verification) { |t| t.verification ? link_to("Verification ##{t.verification_id}", admin_verification_path(t.verification)) : "N/A" }
      row :action
      row :status do |t|
        status_tag t.status, class: case t.status
                                    when "confirmed" then "ok"
                                    when "failed" then "error"
                                    else "default"
                                    end
      end
      row :tx_hash do |t|
        if t.tx_hash.present? && chain&.explorer_url.present?
          link_to t.tx_hash, "#{chain.explorer_url}/tx/#{t.tx_hash}", target: "_blank", rel: "noopener"
        else
          t.tx_hash || "N/A"
        end
      end
      row :error_message
      row :payload do |t|
        pre JSON.pretty_generate(t.payload) if t.payload
      end
      row :signature
      row :created_at
    end
  end
end
