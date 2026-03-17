# frozen_string_literal: true

ActiveAdmin.register User do
  menu priority: 4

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
      addr = u.starknet_address.to_s
      addr.length > 13 ? "#{addr[0..9]}..." : addr
    end
    column :trust_score do |u|
      color = u.trust_score >= 80 ? "#22c55e" : u.trust_score >= 40 ? "#f59e0b" : "#ef4444"
      status_tag u.trust_score.to_s, style: "background: #{color}; color: #fff;"
    end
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
      row :trust_score do |u|
        color = if u.trust_score >= 80 then "#22c55e"
        elsif u.trust_score >= 40 then "#f59e0b"
        else "#ef4444"
        end
        span style: "color: #{color}; font-weight: 700; font-size: 18px;" do
          text_node u.trust_score.to_s
        end
      end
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

    # ── P1: Risk Summary ──
    panel "Risk Summary" do
      win_rate = if (resource.matches_won + resource.matches_lost) > 0
        ((resource.matches_won.to_f / (resource.matches_won + resource.matches_lost)) * 100).round(1)
      end

      dispute_count = resource.match_players.joins(:match).where(matches: { status: "disputed" }).count
      open_tickets = Support::Ticket.where(user: resource, status: %w[open in_progress]).count
      last_match = resource.match_players.joins(:match).maximum("matches.created_at")

      columns do
        column do
          div style: "text-align: center; padding: 12px;" do
            div style: "font-size: 24px; font-weight: 700; color: #{dispute_count > 0 ? '#ef4444' : '#22c55e'};" do
              text_node dispute_count.to_s
            end
            div style: "font-size: 12px; color: #6b7280;" do
              text_node "Disputes"
            end
          end
        end
        column do
          div style: "text-align: center; padding: 12px;" do
            div style: "font-size: 24px; font-weight: 700;" do
              text_node win_rate ? "#{win_rate}%" : "N/A"
            end
            div style: "font-size: 12px; color: #6b7280;" do
              text_node "Win Rate"
            end
          end
        end
        column do
          div style: "text-align: center; padding: 12px;" do
            div style: "font-size: 24px; font-weight: 700; color: #{open_tickets > 0 ? '#f59e0b' : '#6b7280'};" do
              if open_tickets > 0
                a href: admin_support_tickets_path(q: { user_id_eq: resource.id }) do
                  text_node open_tickets.to_s
                end
              else
                text_node "0"
              end
            end
            div style: "font-size: 12px; color: #6b7280;" do
              text_node "Open Tickets"
            end
          end
        end
        column do
          div style: "text-align: center; padding: 12px;" do
            div style: "font-size: 16px; font-weight: 600;" do
              text_node last_match ? time_ago_in_words(last_match) + " ago" : "Never"
            end
            div style: "font-size: 12px; color: #6b7280;" do
              text_node "Last Match"
            end
          end
        end
      end
    end

    panel "Match History" do
      table_for resource.matches.includes(:game, :token, :match_players).order(created_at: :desc).limit(20) do
        column(:id) { |m| link_to m.id, admin_match_path(m) }
        column :game
        column :status do |m|
          status_tag m.status
        end
        column :wager_display
        column :created_at
      end
    end
  end

  # ── P0: Ban with reason form ──
  member_action :ban, method: :put do
    authorize! :ban, resource
    reason = params[:reason].to_s.strip.presence || "Banned by admin"
    resource.update!(banned: true, ban_reason: reason)
    Trust::ScoreCalculator.new(user: resource, event: :fraud_detected).call if defined?(Trust::ScoreCalculator)
    redirect_to admin_user_path(resource), notice: "User banned: #{reason}"
  end

  member_action :unban, method: :put do
    authorize! :unban, resource
    resource.update!(banned: false, ban_reason: nil)
    redirect_to admin_user_path(resource), notice: "User unbanned"
  end

  action_item :ban, only: :show, if: -> { !resource.banned? && can?(:ban, resource) } do
    # Render a mini form for ban reason
    text_node link_to("Ban User", "#", onclick: "document.getElementById('ban-reason-form').style.display='block'; return false;")
  end

  action_item :unban, only: :show, if: -> { resource.banned? && can?(:unban, resource) } do
    link_to "Unban User", unban_admin_user_path(resource), method: :put
  end

  sidebar "Ban User", only: :show, if: -> { !resource.banned? && can?(:ban, resource) } do
    div id: "ban-reason-form", style: "display:none;" do
      form action: ban_admin_user_path(resource), method: :post do |_f|
        input type: "hidden", name: "_method", value: "put"
        input type: "hidden", name: "authenticity_token", value: form_authenticity_token
        div style: "margin-bottom: 12px;" do
          label "Ban Reason:", style: "display: block; font-weight: 600; margin-bottom: 4px;"
          textarea name: "reason", rows: 3, style: "width: 100%; padding: 8px; border: 1px solid #d1d5db; border-radius: 6px;",
            placeholder: "Explain why this user is being banned..."
        end
        input type: "submit", value: "Confirm Ban",
          style: "background: #ef4444; color: #fff; border: none; padding: 8px 16px; border-radius: 6px; cursor: pointer; font-weight: 600;",
          data: { confirm: "Are you sure you want to ban this user?" }
      end
    end
  end
end
