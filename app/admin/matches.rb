# frozen_string_literal: true

ActiveAdmin.register Match do
  menu priority: 4

  permit_params :status, :winner_id, :dispute_reason

  controller do
    def scoped_collection
      super.includes(:match_players, :game, :token, :winner)
    end
  end

  scope :all
  scope("Waiting") { |s| s.where(status: "waiting") }
  scope("Active") { |s| s.where(status: "matched") }
  scope("Pending Verification") { |s| s.where(status: "pending_verification") }
  scope("Disputed") { |s| s.where(status: "disputed") }
  scope("Settled") { |s| s.where(status: "settled") }

  filter :game
  filter :status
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
    column("Players") { |m| m.match_players.count }
    column :winner do |m|
      m.winner&.display_name
    end
    column :created_at
    actions
  end

  show do
    attributes_table do
      row :id
      row :game
      row :status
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
      row :chain_tx_hash
      row :winner do |m|
        m.winner ? link_to(m.winner.display_name, admin_user_path(m.winner)) : "N/A"
      end
      row :dispute_reason
      row :expires_at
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
        column :joined_at
      end
    end

    panel "Verifications (Game API)" do
      table_for resource.verifications.order(created_at: :desc) do
        column :id
        column :status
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
        column :status
        column :tx_hash
        column :created_at
      end
    end
  end

  member_action :resolve_dispute, method: :put do
    winner = User.find(params[:winner_id])
    resource.update!(winner: winner)
    resource.resolve! if resource.disputed?
    resource.match_players.find_by(user: winner)&.update!(result: "win")
    resource.match_players.where.not(user: winner).update_all(result: "loss")
    OracleSettlementJob.perform_later(resource.id)
    redirect_to admin_match_path(resource), notice: "Dispute resolved. Winner: #{winner.display_name}"
  end

  action_item :resolve, only: :show, if: -> { resource.disputed? } do
    players = resource.match_players.includes(:user).map { |mp| [ mp.user.display_name, mp.user.id ] }
    # Simple link for each player
    div do
      span "Resolve dispute - select winner:"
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
end
