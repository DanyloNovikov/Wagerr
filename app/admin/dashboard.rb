# frozen_string_literal: true

require "bigdecimal"
require "bigdecimal/util"

ActiveAdmin.register_page "Dashboard" do
  menu priority: 1, label: "Dashboard"

  content title: "StarkZeal Dashboard" do
    chain = Chain.current
    tokens = Token.where(chain: Chain.current).active.ordered

    # ── Gather all stats — single GROUP BY query per table ──
    match_counts = Match.group(:status).count
    total_matches      = match_counts.values.sum
    waiting_matches    = match_counts["waiting"].to_i
    pending_dep_matches = match_counts["pending_deposits"].to_i
    matched_matches    = match_counts["matched"].to_i
    pv_matches         = match_counts["pending_verification"].to_i
    disputed_matches   = match_counts["disputed"].to_i
    settled_matches    = match_counts["settled"].to_i
    cancelled_matches  = match_counts["cancelled"].to_i
    active_matches     = waiting_matches + pending_dep_matches + matched_matches + pv_matches

    total_users  = User.count
    active_games = Game.active.count
    active_tokens = Token.where(chain: Chain.current).active.count
    banned_users = User.where(banned: true).count

    # Time-based stats
    today_matches = Match.where("created_at >= ?", Time.current.beginning_of_day).count
    week_matches  = Match.where("created_at >= ?", 7.days.ago).count
    today_users   = User.where("created_at >= ?", Time.current.beginning_of_day).count
    week_users    = User.where("created_at >= ?", 7.days.ago).count

    is_super_admin = current_admin_user.super_admin?

    # Volume per token — BigDecimal to avoid float precision loss on large wei values
    total_volume_by_token = {}
    escrow_balances = {}

    if is_super_admin
      tokens.each do |t|
        vol_wei = Match.where(status: "settled", token: t).sum("CAST(wager_amount_wei AS numeric)") * 2
        total_volume_by_token[t.code] = (vol_wei.to_d / BigDecimal(10)**t.decimals).round(4)
      end

      # On-chain balances (best-effort; RPC may be unavailable)
      begin
        reader = Starknet::ContractReader.new
        tokens.each do |t|
          bal = begin; reader.escrow_balance(t.contract_address); rescue StandardError; nil; end
          escrow_balances[t.code] = bal ? (bal.to_d / BigDecimal(10)**t.decimals).round(6) : nil
        end
      rescue StandardError
        # RPC unavailable — escrow_balances stays empty
      end
    end

    # Verification stats — single GROUP BY query
    v_counts    = Verification.group(:status).count
    v_pending   = v_counts["pending"].to_i
    v_confirmed = v_counts["confirmed"].to_i
    v_failed    = v_counts["disputed"].to_i + v_counts["failed"].to_i

    # Oracle transaction stats — single GROUP BY query
    o_counts        = OracleTransaction.group(:status).count
    oracle_pending  = o_counts["pending"].to_i
    oracle_confirmed = o_counts["confirmed"].to_i
    oracle_failed   = o_counts["failed"].to_i
    oracle_total    = o_counts.values.sum

    # ── Network Banner (super_admin only) ──
    if is_super_admin
      div class: "aa-banner" do
      div class: "aa-banner__row" do
        div do
          div(class: "aa-banner__label") { text_node "Active Network" }
          div(class: "aa-banner__title") { text_node chain&.name || "Not configured" }
        end
        if chain
          div class: "aa-text-right" do
            span class: "aa-network-badge", style: "background: #{chain.active? ? '#22c55e' : '#ef4444'};" do
              text_node chain.network.upcase
            end
          end
        end
      end

      if chain
        div class: "aa-banner__grid" do
          [
            [ "ESCROW CONTRACT", chain.escrow_contract_address ],
            [ "ORACLE WALLET", chain.oracle_wallet_address ],
            [ "CHAIN ID", chain.chain_id ]
          ].each do |lbl, val|
            div do
              div(class: "aa-banner__meta-label") { text_node lbl }
              if val.present?
                display_val = val.length > 20 ? "#{val[0..9]}...#{val[-6..]}" : val
                div(class: "aa-banner__meta-value") { text_node display_val }
              else
                div(class: "aa-banner__meta-empty") { text_node "Not set" }
              end
            end
          end
        end
      end
    end
    end # if is_super_admin (network banner)

    # ── Main Stats Cards (6 cards) ──
    div class: "aa-grid-6" do
      [
        { label: "Users", value: total_users, sub: "+#{today_users} today", color: "#3b82f6", bg: "rgba(59,130,246,0.15)", icon: "\u{1F464}", url: admin_users_path },
        { label: "Total Matches", value: total_matches, sub: "+#{today_matches} today", color: "#8b5cf6", bg: "rgba(139,92,246,0.15)", icon: "\u{2694}\u{FE0F}", url: admin_matches_path },
        { label: "Active", value: active_matches, sub: "in progress", color: "#f59e0b", bg: "rgba(245,158,11,0.15)", icon: "\u{1F525}", url: admin_matches_path(scope: "Playing") },
        { label: "Settled", value: settled_matches, color: "#22c55e", bg: "rgba(34,197,94,0.15)", icon: "\u{2705}", url: admin_matches_path(scope: "Settled") },
        { label: "Cancelled", value: cancelled_matches, color: "#9E95B5", bg: "rgba(158,149,181,0.15)", icon: "\u{274C}", url: admin_matches_path(scope: "Cancelled") },
        { label: "Disputed", value: disputed_matches, color: disputed_matches > 0 ? "#ef4444" : "#9E95B5", bg: disputed_matches > 0 ? "rgba(239,68,68,0.15)" : "rgba(158,149,181,0.15)", icon: "\u{26A0}\u{FE0F}", url: admin_matches_path(scope: "Disputed") }
      ].each do |card|
        a href: card[:url], class: "aa-stat-card", style: "border-left: 4px solid #{card[:color]};" do
          div class: "aa-stat-card__inner" do
            div do
              div(class: "aa-label") { text_node card[:label] }
              div(class: "aa-value") { text_node card[:value].to_s }
              if card[:sub]
                div style: "font-size: 11px; color: #{card[:color]}; margin-top: 2px;" do
                  text_node card[:sub]
                end
              end
            end
            div class: "aa-icon-box", style: "background: #{card[:bg]};" do
              text_node card[:icon]
            end
          end
        end
      end
    end

    # ── Match Pipeline + Escrow Balances + Volume ──
    div class: "aa-grid-3" do
      # Match pipeline
      div class: "aa-card" do
        div(class: "aa-section-title") { text_node "Match Pipeline" }
        [
          { label: "Waiting", count: waiting_matches, color: "#f59e0b", bg: "rgba(245,158,11,0.15)" },
          { label: "Pending Deposits", count: pending_dep_matches, color: "#f97316", bg: "rgba(249,115,22,0.15)" },
          { label: "Matched (Playing)", count: matched_matches, color: "#3b82f6", bg: "rgba(59,130,246,0.15)" },
          { label: "Pending Verification", count: pv_matches, color: "#8b5cf6", bg: "rgba(139,92,246,0.15)" },
          { label: "Disputed", count: disputed_matches, color: "#ef4444", bg: "rgba(239,68,68,0.15)" }
        ].each do |row|
          div class: "aa-row" do
            div class: "aa-row__left" do
              div class: "aa-dot", style: "background: #{row[:color]};" do end
              span(class: "aa-text-secondary", style: "font-size: 13px;") { text_node row[:label] }
            end
            span class: "aa-badge", style: "background: #{row[:bg]}; color: #{row[:color]};" do
              text_node row[:count].to_s
            end
          end
        end
      end

      if is_super_admin
        # Escrow contract balances
        div class: "aa-card" do
          div(class: "aa-section-title") { text_node "Escrow Contract" }
          tokens.each do |t|
            bal = escrow_balances[t.code]
            div class: "aa-row-10" do
              div class: "aa-row__left-10" do
                div class: "aa-icon-box-sm", style: "background: rgba(16,185,129,0.15); color: #10b981;" do
                  text_node t.symbol[0]
                end
                span(class: "aa-text-bold", style: "font-size: 14px;") { text_node t.code }
              end
              div class: "aa-text-right" do
                if bal
                  div(class: "aa-value-18") { text_node bal.to_s }
                else
                  div(class: "aa-text-dim", style: "font-size: 14px;") { text_node "N/A" }
                end
              end
            end
          end
          div class: "aa-text-center", style: "margin-top: 12px;" do
            a href: admin_treasury_path, class: "aa-link" do
              text_node "View Treasury Details \u2192"
            end
          end
        end

        # Volume by token
        div class: "aa-card" do
          div(class: "aa-section-title") { text_node "Trading Volume (Settled)" }
          tokens.each do |t|
            vol = total_volume_by_token[t.code] || 0
            div class: "aa-row-10" do
              div class: "aa-row__left-10" do
                div class: "aa-icon-box-sm", style: "background: rgba(139,92,246,0.15); color: #8b5cf6;" do
                  text_node t.symbol[0]
                end
                span(class: "aa-text-bold", style: "font-size: 14px;") { text_node t.code }
              end
              div class: "aa-text-right" do
                div(class: "aa-value-18") { text_node vol.to_s }
                div(class: "aa-text-muted", style: "font-size: 11px;") { text_node "total pot" }
              end
            end
          end
          div class: "aa-summary-footer", style: "margin-top: 14px;" do
            div(class: "aa-summary-footer__label") { text_node "THIS WEEK" }
            div(class: "aa-summary-footer__value") { text_node "#{week_matches} matches" }
          end
        end
      end
    end

    # ── Platform + Verification + Oracle Txs ──
    div class: "aa-grid-3" do
      # Platform
      div class: "aa-card" do
        div(class: "aa-section-title") { text_node "Platform" }
        [
          { label: "Active Games", value: active_games, color: "#3b82f6" },
          { label: "Active Tokens", value: active_tokens, color: "#8b5cf6" },
          { label: "Banned Users", value: banned_users, color: banned_users > 0 ? "#ef4444" : "#9E95B5" },
          { label: "Users (7d)", value: week_users, color: "#22c55e" }
        ].each do |row|
          div class: "aa-row-6" do
            span(class: "aa-text-muted", style: "font-size: 13px;") { text_node row[:label] }
            span style: "font-size: 14px; font-weight: 600; color: #{row[:color]};" do
              text_node row[:value].to_s
            end
          end
        end
      end

      # Verification pipeline
      div class: "aa-card" do
        div(class: "aa-section-title") { text_node "Verification Pipeline" }
        div class: "aa-grid-3-tight" do
          [
            { label: "Pending", value: v_pending, color: "#d97706", bg: "rgba(217,119,6,0.15)" },
            { label: "Confirmed", value: v_confirmed, color: "#059669", bg: "rgba(5,150,105,0.15)" },
            { label: "Failed", value: v_failed, color: "#dc2626", bg: "rgba(220,38,38,0.15)" }
          ].each do |item|
            div class: "aa-stat-block", style: "background: #{item[:bg]};" do
              div(class: "aa-stat-block__value", style: "color: #{item[:color]};") { text_node item[:value].to_s }
              div(class: "aa-stat-block__label", style: "color: #{item[:color]};") { text_node item[:label] }
            end
          end
        end
        total_v = v_pending + v_confirmed + v_failed
        if total_v > 0
          rate = ((v_confirmed.to_f / total_v) * 100).round(1)
          div class: "aa-summary-footer", style: "font-size: 12px;" do
            text_node "Success rate: "
            span(style: "font-weight: 700; color: #059669;") { text_node "#{rate}%" }
          end
        end
      end

      # Oracle transactions
      div class: "aa-card" do
        div(class: "aa-section-title") { text_node "Oracle Transactions" }
        div class: "aa-grid-3-tight" do
          [
            { label: "Pending", value: oracle_pending, color: "#d97706", bg: "rgba(217,119,6,0.15)" },
            { label: "Confirmed", value: oracle_confirmed, color: "#059669", bg: "rgba(5,150,105,0.15)" },
            { label: "Failed", value: oracle_failed, color: "#dc2626", bg: "rgba(220,38,38,0.15)" }
          ].each do |item|
            div class: "aa-stat-block", style: "background: #{item[:bg]};" do
              div(class: "aa-stat-block__value", style: "color: #{item[:color]};") { text_node item[:value].to_s }
              div(class: "aa-stat-block__label", style: "color: #{item[:color]};") { text_node item[:label] }
            end
          end
        end
        div class: "aa-summary-footer", style: "font-size: 12px;" do
          text_node "Total: "
          span(class: "aa-text-primary", style: "font-weight: 700;") { text_node oracle_total.to_s }
        end
      end
    end
  end
end
