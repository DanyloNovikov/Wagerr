# frozen_string_literal: true

ActiveAdmin.register Match do
  menu priority: 5

  permit_params :dispute_reason

  controller do
    def scoped_collection
      super.includes(:match_players, :game, :token, :winner)
    end
  end

  scope :all
  scope("Waiting") { |s| s.where(status: "waiting") }
  scope("Pending Deposits") { |s| s.where(status: "pending_deposits") }
  scope("Playing") { |s| s.where(status: "matched") }
  scope("Pending Verification") { |s| s.where(status: "pending_verification") }
  scope("Disputed") { |s| s.where(status: "disputed") }
  scope("Settled") { |s| s.where(status: "settled") }
  scope("Cancelled") { |s| s.where(status: "cancelled") }

  filter :game
  filter :status, as: :select, collection: Match.aasm.states.map { |s| [ s.name.to_s.humanize, s.name ] }
  filter :wager_amount_wei
  filter :created_at
  filter :winner_id

  index do
    selectable_column
    id_column
    column :game
    column :status do |m|
      status_tag m.status, class: case m.status
                                  when "settled" then "ok"
                                  when "disputed" then "error"
                                  when "waiting" then "warning"
                                  else "default"
                                  end
    end
    column :wager_display
    column("Players") { |m| m.match_players.size }
    column :winner do |m|
      m.winner&.display_name
    end
    column :created_at
    actions
  end

  show do
    chain = Chain.current

    attributes_table do
      row :id
      row :game
      row :status do |m|
        status_tag m.status
      end
      row :wager_amount_wei
      row :wager_display
      row :token do |m|
        if m.token
          link_to "#{m.token.code} (#{m.token.name})", admin_token_path(m.token)
        else
          "N/A"
        end
      end
      row :commission_rate
      row :contract_match_id
      row :chain_tx_hash do |m|
        if m.chain_tx_hash.present? && chain&.explorer_url.present?
          link_to m.chain_tx_hash, "#{chain.explorer_url}/tx/#{m.chain_tx_hash}", target: "_blank", rel: "noopener"
        else
          m.chain_tx_hash || "N/A"
        end
      end
      row :winner do |m|
        m.winner ? link_to(m.winner.display_name, admin_user_path(m.winner)) : "N/A"
      end
      row :dispute_reason
      row :resolution_notes
      row :expires_at do |m|
        if m.respond_to?(:expires_at) && m.expires_at.present?
          expired = m.expires_at < Time.current && !m.settled? && !m.cancelled?
          style = expired ? "color: #ef4444; font-weight: 600;" : ""
          span style: style do
            text_node "#{m.expires_at.strftime('%Y-%m-%d %H:%M')}#{expired ? ' (EXPIRED)' : ''}"
          end
        else
          "N/A"
        end
      end
      row :started_at
      row :completed_at
      row :created_at
    end

    panel "Players" do
      table_for resource.match_players.includes(:user) do
        column :role
        column(:user) { |mp| link_to mp.user.display_name, admin_user_path(mp.user) }
        column :in_game_name
        column :result
        column :deposited
        column :deposit_tx_hash do |mp|
          if mp.deposit_tx_hash.present? && chain&.explorer_url.present?
            link_to "#{mp.deposit_tx_hash[0..15]}...", "#{chain.explorer_url}/tx/#{mp.deposit_tx_hash}",
              target: "_blank", rel: "noopener"
          elsif mp.deposit_tx_hash.present?
            "#{mp.deposit_tx_hash[0..15]}..."
          else
            "-"
          end
        end
        column :joined_at
      end
    end

    panel "Verifications (Game API)" do
      table_for resource.verifications.order(created_at: :desc) do
        column :id
        column :status do |v|
          css_class = case v.status
          when "confirmed" then "ok"
          when "rejected", "error" then "error"
          else "warning"
          end
          status_tag v.status, class: css_class
        end
        column :winner_detected
        column :confidence_score
        column("Source") { |v| v.source }
        column :error_message
        column :verified_at
      end
    end

    panel "Oracle Transactions" do
      table_for OracleTransaction.where(match: resource).order(created_at: :desc) do
        column :id
        column :action
        column :status do |t|
          status_tag t.status, class: case t.status
                                      when "confirmed" then "ok"
                                      when "failed" then "error"
                                      else "default"
                                      end
        end
        column :tx_hash do |t|
          if t.tx_hash.present? && chain&.explorer_url.present?
            link_to "#{t.tx_hash[0..15]}...", "#{chain.explorer_url}/tx/#{t.tx_hash}",
              target: "_blank", rel: "noopener"
          elsif t.tx_hash.present?
            "#{t.tx_hash[0..15]}..."
          else
            "N/A"
          end
        end
        column :created_at
      end
    end
  end

  # ── P0: Resolve dispute with notes ──
  member_action :resolve_dispute, method: :put do
    authorize! :resolve_dispute, resource
    winner_player = resource.match_players.includes(:user).find_by(user_id: params[:winner_id])
    unless winner_player
      redirect_to admin_match_path(resource), alert: "Selected user is not a participant in this match"
      return
    end
    winner = winner_player.user

    ActiveRecord::Base.transaction do
      resource.with_lock do
        raise AASM::InvalidTransition, "Match is not disputed" unless resource.disputed?

        resource.update!(winner: winner, resolution_notes: params[:resolution_notes].to_s.strip.presence)
        resource.resolve!
        resource.match_players.find_by(user: winner)&.update!(result: "win")
        resource.match_players.where.not(user: winner).update_all(result: "loss")
      end
    end

    OracleSettlementJob.perform_later(resource.id)
    redirect_to admin_match_path(resource), notice: "Dispute resolved. Winner: #{winner.display_name}"
  rescue AASM::InvalidTransition => e
    redirect_to admin_match_path(resource), alert: "Cannot resolve: #{e.message}"
  end

  # ── P0: Cancel stuck matches ──
  member_action :cancel_match, method: :put do
    authorize! :cancel_match, resource
    ActiveRecord::Base.transaction do
      resource.with_lock do
        resource.cancel!
      end
    end

    has_deposits = resource.match_players.where(deposited: true).exists?
    OracleRefundJob.perform_later(resource.id) if has_deposits

    redirect_to admin_match_path(resource),
      notice: "Match cancelled.#{has_deposits ? ' Refund job enqueued.' : ''}"
  rescue AASM::InvalidTransition
    redirect_to admin_match_path(resource), alert: "Cannot cancel match from its current state"
  end

  action_item :resolve, only: :show, if: -> { resource.disputed? && can?(:resolve_dispute, resource) } do
    div do
      span "Resolve dispute — select winner:", style: "font-weight: 600; margin-right: 8px;"
      resource.match_players.includes(:user).each do |mp|
        span do
          link_to mp.user.display_name,
            resolve_dispute_admin_match_path(resource, winner_id: mp.user.id),
            method: :put, data: { confirm: "Set #{mp.user.display_name} as winner?" },
            class: "action-item-button"
        end
      end
    end
  end

  action_item :cancel, only: :show, if: -> { resource.may_cancel? && can?(:cancel_match, resource) } do
    link_to "Cancel Match", cancel_match_admin_match_path(resource), method: :put,
      data: { confirm: "Cancel this match? This cannot be undone. A refund will be issued if deposits exist." }
  end
end
