# frozen_string_literal: true

ActiveAdmin.register_page "Dashboard" do
  menu priority: 1, label: "Dashboard"

  content title: "StarkZeal Dashboard" do
    chain = Chain.current
    tokens = Token.active.ordered

    # ── Gather all stats ──
    total_users = User.count
    total_matches = Match.count
    active_matches = Match.where(status: %w[waiting pending_deposits matched pending_verification]).count
    waiting_matches = Match.where(status: "waiting").count
    pending_dep_matches = Match.where(status: "pending_deposits").count
    matched_matches = Match.where(status: "matched").count
    pv_matches = Match.where(status: "pending_verification").count
    disputed_matches = Match.where(status: "disputed").count
    settled_matches = Match.where(status: "settled").count
    cancelled_matches = Match.where(status: "cancelled").count
    active_games = Game.active.count
    active_tokens = Token.active.count
    banned_users = User.where(banned: true).count
    # Time-based stats
    today_matches = Match.where("created_at >= ?", Time.current.beginning_of_day).count
    week_matches = Match.where("created_at >= ?", 7.days.ago).count
    today_users = User.where("created_at >= ?", Time.current.beginning_of_day).count
    week_users = User.where("created_at >= ?", 7.days.ago).count

    # Volume per token
    total_volume_by_token = {}
    tokens.each do |t|
      settled_for = Match.where(status: "settled", token: t)
      vol_wei = settled_for.sum("CAST(wager_amount_wei AS numeric)") * 2
      total_volume_by_token[t.code] = (vol_wei.to_f / (10**t.decimals)).round(4)
    end

    # On-chain balances (best-effort)
    escrow_balances = {}
    begin
      reader = Starknet::ContractReader.new
      tokens.each do |t|
        bal = reader.escrow_balance(t.contract_address) rescue nil
        escrow_balances[t.code] = bal ? (bal.to_f / (10**t.decimals)).round(6) : nil
      end
    rescue
      # RPC unavailable
    end

    # Verification stats
    v_pending = Verification.where(status: "pending").count
    v_confirmed = Verification.where(status: "confirmed").count
    v_failed = Verification.where(status: %w[disputed failed]).count

    # Oracle transactions
    oracle_pending = OracleTransaction.where(status: "pending").count
    oracle_confirmed = OracleTransaction.where(status: "confirmed").count
    oracle_failed = OracleTransaction.where(status: "failed").count

    # ── Network Banner ──
    div style: "background: linear-gradient(135deg, #1a1a2e 0%, #16213e 50%, #0f3460 100%); border-radius: 12px; padding: 24px; margin-bottom: 24px; color: #fff;" do
      div style: "display: flex; justify-content: space-between; align-items: center;" do
        div do
          div style: "font-size: 13px; text-transform: uppercase; letter-spacing: 1px; opacity: 0.7; margin-bottom: 4px;" do
            text_node "Active Network"
          end
          div style: "font-size: 24px; font-weight: 700;" do
            text_node chain&.name || "Not configured"
          end
        end
        if chain
          div style: "text-align: right;" do
            span style: "background: #{chain.active? ? '#22c55e' : '#ef4444'}; padding: 4px 12px; border-radius: 20px; font-size: 12px; font-weight: 600;" do
              text_node chain.network.upcase
            end
          end
        end
      end

      if chain
        div style: "display: grid; grid-template-columns: repeat(3, 1fr); gap: 16px; margin-top: 20px; padding-top: 20px; border-top: 1px solid rgba(255,255,255,0.15);" do
          [
            [ "ESCROW CONTRACT", chain.escrow_contract_address ],
            [ "ORACLE WALLET", chain.oracle_wallet_address ],
            [ "CHAIN ID", chain.chain_id ]
          ].each do |lbl, val|
            div do
              div style: "font-size: 11px; opacity: 0.6; margin-bottom: 2px;" do
                text_node lbl
              end
              if val.present?
                display_val = val.length > 20 ? "#{val[0..9]}...#{val[-6..]}" : val
                div style: "font-size: 13px; font-family: monospace;" do
                  text_node display_val
                end
              else
                div style: "font-size: 13px; opacity: 0.4;" do
                  text_node "Not set"
                end
              end
            end
          end
        end
      end
    end

    # ── Main Stats Cards (6 cards) ──
    div style: "display: grid; grid-template-columns: repeat(6, 1fr); gap: 12px; margin-bottom: 24px;" do
      [
        { label: "Users", value: total_users, sub: "+#{today_users} today", color: "#3b82f6", bg: "#eff6ff", icon: "&#x1F464;" },
        { label: "Total Matches", value: total_matches, sub: "+#{today_matches} today", color: "#8b5cf6", bg: "#f5f3ff", icon: "&#x2694;&#xFE0F;" },
        { label: "Active", value: active_matches, sub: "in progress", color: "#f59e0b", bg: "#fffbeb", icon: "&#x1F525;" },
        { label: "Settled", value: settled_matches, color: "#22c55e", bg: "#f0fdf4", icon: "&#x2705;" },
        { label: "Cancelled", value: cancelled_matches, color: "#6b7280", bg: "#f9fafb", icon: "&#x274C;" },
        { label: "Disputed", value: disputed_matches, color: disputed_matches > 0 ? "#ef4444" : "#6b7280", bg: disputed_matches > 0 ? "#fef2f2" : "#f9fafb", icon: "&#x26A0;&#xFE0F;" }
      ].each do |card|
        div style: "background: #fff; border-radius: 10px; padding: 16px; border-left: 4px solid #{card[:color]}; box-shadow: 0 1px 3px rgba(0,0,0,0.08);" do
          div style: "display: flex; justify-content: space-between; align-items: flex-start;" do
            div do
              div style: "font-size: 11px; color: #6b7280; text-transform: uppercase; letter-spacing: 0.5px;" do
                text_node card[:label]
              end
              div style: "font-size: 28px; font-weight: 700; color: #111; margin-top: 2px;" do
                text_node card[:value].to_s
              end
              if card[:sub]
                div style: "font-size: 11px; color: #{card[:color]}; margin-top: 2px;" do
                  text_node card[:sub]
                end
              end
            end
            div style: "width: 40px; height: 40px; background: #{card[:bg]}; border-radius: 10px; display: flex; align-items: center; justify-content: center; font-size: 20px;" do
              text_node card[:icon].html_safe
            end
          end
        end
      end
    end

    # ── Match Pipeline + Escrow Balances + Volume ──
    div style: "display: grid; grid-template-columns: 1fr 1fr 1fr; gap: 16px; margin-bottom: 24px;" do
      # Match pipeline
      div style: "background: #fff; border-radius: 10px; padding: 20px; box-shadow: 0 1px 3px rgba(0,0,0,0.08);" do
        div style: "font-size: 13px; font-weight: 600; color: #374151; margin-bottom: 14px; padding-bottom: 8px; border-bottom: 1px solid #e5e7eb;" do
          text_node "Match Pipeline"
        end
        [
          { label: "Waiting", count: waiting_matches, color: "#f59e0b", bg: "#fef3c7" },
          { label: "Pending Deposits", count: pending_dep_matches, color: "#f97316", bg: "#fff7ed" },
          { label: "Matched (Playing)", count: matched_matches, color: "#3b82f6", bg: "#dbeafe" },
          { label: "Pending Verification", count: pv_matches, color: "#8b5cf6", bg: "#ede9fe" },
          { label: "Disputed", count: disputed_matches, color: "#ef4444", bg: "#fee2e2" }
        ].each do |row|
          div style: "display: flex; justify-content: space-between; align-items: center; padding: 8px 0; border-bottom: 1px solid #f9fafb;" do
            div style: "display: flex; align-items: center; gap: 8px;" do
              div style: "width: 8px; height: 8px; border-radius: 50%; background: #{row[:color]};" do end
              span style: "font-size: 13px; color: #374151;" do
                text_node row[:label]
              end
            end
            span style: "background: #{row[:bg]}; color: #{row[:color]}; padding: 2px 10px; border-radius: 12px; font-size: 13px; font-weight: 700;" do
              text_node row[:count].to_s
            end
          end
        end
      end

      # Escrow contract balances
      div style: "background: #fff; border-radius: 10px; padding: 20px; box-shadow: 0 1px 3px rgba(0,0,0,0.08);" do
        div style: "font-size: 13px; font-weight: 600; color: #374151; margin-bottom: 14px; padding-bottom: 8px; border-bottom: 1px solid #e5e7eb;" do
          text_node "Escrow Contract"
        end
        tokens.each do |t|
          bal = escrow_balances[t.code]
          div style: "display: flex; justify-content: space-between; align-items: center; padding: 10px 0; border-bottom: 1px solid #f9fafb;" do
            div style: "display: flex; align-items: center; gap: 10px;" do
              div style: "width: 32px; height: 32px; background: #ecfdf5; border-radius: 8px; display: flex; align-items: center; justify-content: center; font-weight: 700; color: #10b981; font-size: 14px;" do
                text_node t.symbol[0]
              end
              span style: "font-size: 14px; font-weight: 600; color: #111;" do
                text_node t.code
              end
            end
            div style: "text-align: right;" do
              if bal
                div style: "font-size: 18px; font-weight: 700; color: #111;" do
                  text_node bal.to_s
                end
              else
                div style: "font-size: 14px; color: #9ca3af;" do
                  text_node "N/A"
                end
              end
            end
          end
        end
        div style: "margin-top: 12px; text-align: center;" do
          a href: admin_treasury_path, style: "font-size: 12px; color: #3b82f6; text-decoration: none; font-weight: 500;" do
            text_node "View Treasury Details &#x2192;".html_safe
          end
        end
      end

      # Volume by token
      div style: "background: #fff; border-radius: 10px; padding: 20px; box-shadow: 0 1px 3px rgba(0,0,0,0.08);" do
        div style: "font-size: 13px; font-weight: 600; color: #374151; margin-bottom: 14px; padding-bottom: 8px; border-bottom: 1px solid #e5e7eb;" do
          text_node "Trading Volume (Settled)"
        end
        tokens.each do |t|
          vol = total_volume_by_token[t.code] || 0
          div style: "display: flex; justify-content: space-between; align-items: center; padding: 10px 0; border-bottom: 1px solid #f9fafb;" do
            div style: "display: flex; align-items: center; gap: 10px;" do
              div style: "width: 32px; height: 32px; background: #f5f3ff; border-radius: 8px; display: flex; align-items: center; justify-content: center; font-weight: 700; color: #8b5cf6; font-size: 14px;" do
                text_node t.symbol[0]
              end
              span style: "font-size: 14px; font-weight: 600; color: #111;" do
                text_node t.code
              end
            end
            div style: "text-align: right;" do
              div style: "font-size: 18px; font-weight: 700; color: #111;" do
                text_node vol.to_s
              end
              div style: "font-size: 11px; color: #6b7280;" do
                text_node "total pot"
              end
            end
          end
        end
        div style: "margin-top: 14px; padding: 10px; background: #f9fafb; border-radius: 6px; text-align: center;" do
          div style: "font-size: 11px; color: #6b7280; margin-bottom: 2px;" do
            text_node "THIS WEEK"
          end
          div style: "font-size: 14px; font-weight: 600; color: #111;" do
            text_node "#{week_matches} matches"
          end
        end
      end
    end

    # ── Platform + Verification + Oracle Txs ──
    div style: "display: grid; grid-template-columns: 1fr 1fr 1fr; gap: 16px; margin-bottom: 24px;" do
      # Platform
      div style: "background: #fff; border-radius: 10px; padding: 20px; box-shadow: 0 1px 3px rgba(0,0,0,0.08);" do
        div style: "font-size: 13px; font-weight: 600; color: #374151; margin-bottom: 14px; padding-bottom: 8px; border-bottom: 1px solid #e5e7eb;" do
          text_node "Platform"
        end
        [
          { label: "Active Games", value: active_games, color: "#3b82f6" },
          { label: "Active Tokens", value: active_tokens, color: "#8b5cf6" },
          { label: "Banned Users", value: banned_users, color: banned_users > 0 ? "#ef4444" : "#6b7280" },
          { label: "Users (7d)", value: week_users, color: "#22c55e" }
        ].each do |row|
          div style: "display: flex; justify-content: space-between; align-items: center; padding: 6px 0;" do
            span style: "font-size: 13px; color: #6b7280;" do
              text_node row[:label]
            end
            span style: "font-size: 14px; font-weight: 600; color: #{row[:color]};" do
              text_node row[:value].to_s
            end
          end
        end
      end

      # Verification pipeline
      div style: "background: #fff; border-radius: 10px; padding: 20px; box-shadow: 0 1px 3px rgba(0,0,0,0.08);" do
        div style: "font-size: 13px; font-weight: 600; color: #374151; margin-bottom: 14px; padding-bottom: 8px; border-bottom: 1px solid #e5e7eb;" do
          text_node "Verification Pipeline"
        end
        div style: "display: grid; grid-template-columns: 1fr 1fr 1fr; gap: 8px; margin-bottom: 12px;" do
          [
            { label: "Pending", value: v_pending, color: "#d97706", bg: "#fef3c7", text_bg: "#92400e" },
            { label: "Confirmed", value: v_confirmed, color: "#059669", bg: "#d1fae5", text_bg: "#065f46" },
            { label: "Failed", value: v_failed, color: "#dc2626", bg: "#fee2e2", text_bg: "#991b1b" }
          ].each do |item|
            div style: "text-align: center; padding: 12px 8px; background: #{item[:bg]}; border-radius: 8px;" do
              div style: "font-size: 24px; font-weight: 700; color: #{item[:color]};" do
                text_node item[:value].to_s
              end
              div style: "font-size: 11px; color: #{item[:text_bg]}; margin-top: 2px;" do
                text_node item[:label]
              end
            end
          end
        end
        total_v = v_pending + v_confirmed + v_failed
        if total_v > 0
          rate = ((v_confirmed.to_f / total_v) * 100).round(1)
          div style: "text-align: center; padding: 8px; background: #f9fafb; border-radius: 6px; font-size: 12px; color: #6b7280;" do
            text_node "Success rate: "
            span style: "font-weight: 700; color: #059669;" do
              text_node "#{rate}%"
            end
          end
        end
      end

      # Oracle transactions
      div style: "background: #fff; border-radius: 10px; padding: 20px; box-shadow: 0 1px 3px rgba(0,0,0,0.08);" do
        div style: "font-size: 13px; font-weight: 600; color: #374151; margin-bottom: 14px; padding-bottom: 8px; border-bottom: 1px solid #e5e7eb;" do
          text_node "Oracle Transactions"
        end
        div style: "display: grid; grid-template-columns: 1fr 1fr 1fr; gap: 8px; margin-bottom: 12px;" do
          [
            { label: "Pending", value: oracle_pending, color: "#d97706", bg: "#fef3c7", text_bg: "#92400e" },
            { label: "Confirmed", value: oracle_confirmed, color: "#059669", bg: "#d1fae5", text_bg: "#065f46" },
            { label: "Failed", value: oracle_failed, color: "#dc2626", bg: "#fee2e2", text_bg: "#991b1b" }
          ].each do |item|
            div style: "text-align: center; padding: 12px 8px; background: #{item[:bg]}; border-radius: 8px;" do
              div style: "font-size: 24px; font-weight: 700; color: #{item[:color]};" do
                text_node item[:value].to_s
              end
              div style: "font-size: 11px; color: #{item[:text_bg]}; margin-top: 2px;" do
                text_node item[:label]
              end
            end
          end
        end
        total_o = OracleTransaction.count
        div style: "text-align: center; padding: 8px; background: #f9fafb; border-radius: 6px; font-size: 12px; color: #6b7280;" do
          text_node "Total: "
          span style: "font-weight: 700; color: #111;" do
            text_node total_o.to_s
          end
        end
      end
    end

    # ── Tables: Recent Matches + Disputed ──
    columns do
      column do
        panel "Recent Matches", style: "border-radius: 10px; overflow: hidden;" do
          table_for Match.order(created_at: :desc).limit(10) do
            column(:id) { |m| link_to "##{m.id}", admin_match_path(m) }
            column(:game) { |m| m.game.name }
            column(:status) { |m|
              colors = { "waiting" => "#f59e0b", "pending_deposits" => "#f97316", "matched" => "#3b82f6", "pending_verification" => "#8b5cf6", "verified" => "#10b981", "settled" => "#22c55e", "disputed" => "#ef4444", "cancelled" => "#6b7280" }
              color = colors[m.status] || "#6b7280"
              span style: "background: #{color}; color: #fff; padding: 2px 8px; border-radius: 4px; font-size: 11px; font-weight: 600;" do
                text_node m.status.humanize
              end
            }
            column(:wager) { |m| m.wager_display }
            column(:players) { |m|
              deposited = m.match_players.where(deposited: true).count
              total = m.match_players.count
              text_node "#{total}/2 (#{deposited} dep)"
            }
            column(:created_at) { |m| time_ago_in_words(m.created_at) + " ago" }
          end
        end
      end

      column do
        panel "Disputed (Action Required)", style: "border-radius: 10px; overflow: hidden;" do
          disputed = Match.where(status: "disputed").order(created_at: :desc).limit(8)
          if disputed.any?
            table_for disputed do
              column(:id) { |m| link_to "##{m.id}", admin_match_path(m) }
              column(:game) { |m| m.game.name }
              column(:wager) { |m| m.wager_display }
              column :dispute_reason
              column(:created_at) { |m| time_ago_in_words(m.created_at) + " ago" }
            end
          else
            div style: "padding: 24px; text-align: center; color: #9ca3af;" do
              text_node "No disputes. All clear!"
            end
          end
        end

        # Recent users
        panel "Recent Users", style: "border-radius: 10px; overflow: hidden; margin-top: 16px;" do
          table_for User.order(created_at: :desc).limit(5) do
            column(:id) { |u| link_to "##{u.id}", admin_user_path(u) }
            column(:address) { |u|
              addr = u.starknet_address || ""
              span style: "font-family: monospace; font-size: 12px;" do
                text_node addr.length > 20 ? "#{addr[0..9]}...#{addr[-6..]}" : addr
              end
            }
            column(:matches) { |u| u.match_players.count }
            column(:trust) { |u|
              color = u.trust_score >= 80 ? "#22c55e" : u.trust_score >= 40 ? "#f59e0b" : "#ef4444"
              span style: "color: #{color}; font-weight: 600;" do
                text_node u.trust_score.to_s
              end
            }
            column(:joined) { |u| time_ago_in_words(u.created_at) + " ago" }
          end
        end
      end
    end
  end
end
