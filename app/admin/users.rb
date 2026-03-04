# frozen_string_literal: true

ActiveAdmin.register User do
  menu priority: 2

  permit_params :nickname, :trust_score, :banned, :ban_reason

  scope :all
  scope :active, default: true
  scope("Banned") { |scope| scope.where(banned: true) }
  scope("Low Trust") { |scope| scope.where("trust_score < ?", 30) }

  filter :starknet_address
  filter :nickname
  filter :trust_score
  filter :banned
  filter :matches_won
  filter :created_at

  index do
    selectable_column
    id_column
    column :display_name
    column :starknet_address do |u|
      "#{u.starknet_address[0..9]}..."
    end
    column :trust_score
    column :matches_won
    column :matches_lost
    column :banned
    column :created_at
    actions
  end

  show do
    attributes_table do
      row :id
      row :starknet_address
      row :nickname
      row :display_name
      row :trust_score
      row :matches_won
      row :matches_lost
      row :matches_drawn
      row :total_wagered_wei
      row :total_won_wei
      row :banned
      row :ban_reason
      row :created_at
      row :updated_at
    end

    panel "Match History" do
      table_for resource.matches.includes(:game, :match_players).order(created_at: :desc).limit(20) do
        column(:id) { |m| link_to m.id, admin_match_path(m) }
        column :game
        column :status
        column :wager_display
        column :created_at
      end
    end
  end

  member_action :ban, method: :put do
    resource.update!(banned: true, ban_reason: params[:reason] || "Banned by admin")
    redirect_to admin_user_path(resource), notice: "User banned"
  end

  member_action :unban, method: :put do
    resource.update!(banned: false, ban_reason: nil)
    redirect_to admin_user_path(resource), notice: "User unbanned"
  end

  action_item :ban, only: :show, if: -> { !resource.banned? } do
    link_to "Ban User", ban_admin_user_path(resource), method: :put,
      data: { confirm: "Are you sure you want to ban this user?" }
  end

  action_item :unban, only: :show, if: -> { resource.banned? } do
    link_to "Unban User", unban_admin_user_path(resource), method: :put
  end
end
