# frozen_string_literal: true

require "bigdecimal"
require "bigdecimal/util"
require "open3"

ActiveAdmin.register_page "Treasury" do
  menu priority: 2, label: "Treasury",
       if: -> { current_active_admin_user&.super_admin? }

  page_action :withdraw, method: :post do
    authorize! :manage, ActiveAdmin::Page, name: "Treasury", namespace_name: "admin"

    oracle_address = Chain.current_oracle_wallet_address
    unless oracle_address.present?
      redirect_to admin_treasury_path, alert: "Oracle wallet address not configured"
      return
    end

    token = Token.find_by(id: params[:token_id])
    unless token
      redirect_to admin_treasury_path, alert: "Invalid token"
      return
    end

    amount = params[:amount]&.strip

    parsed_amount = begin
      parsed = BigDecimal(amount)
      raise ArgumentError if parsed <= 0
      parsed
    rescue ArgumentError, TypeError
      redirect_to admin_treasury_path, alert: "Invalid amount — must be a positive number"
      return
    end

    amount_wei = (parsed_amount * (10**token.decimals)).to_i.to_s

    unless params[:confirmed] == "1"
      session[:pending_withdrawal] = {
        token_id:   token.id,
        amount_wei: amount_wei,
        expires_at: 10.minutes.from_now.iso8601
      }

      @token         = token
      @parsed_amount = parsed_amount
      @recipient     = oracle_address
      @amount_wei    = amount_wei
      render "admin/treasury/confirm_withdraw"
      return
    end

    pending = session.delete(:pending_withdrawal)

    unless pending &&
           Time.parse(pending[:expires_at]) > Time.current &&
           pending[:token_id]   == token.id &&
           pending[:amount_wei] == amount_wei
      redirect_to admin_treasury_path, alert: "Session expired or tampered — please resubmit the withdrawal form"
      return
    end

    transfer = Starknet::TokenTransfer.new
    tx_hash  = transfer.transfer(
      token_address: token.contract_address,
      recipient:     oracle_address,
      amount_wei:    amount_wei
    )

    redirect_to admin_treasury_path, notice: "Withdrawal submitted! TX: #{tx_hash}"
  rescue StandardError => e
    Rails.logger.error("[Treasury#withdraw] #{e.class}: #{e.message}")
    redirect_to admin_treasury_path, alert: "Withdrawal failed — see server logs for details"
  end

  page_action :set_commission, method: :post do
    authorize! :manage, ActiveAdmin::Page, name: "Treasury", namespace_name: "admin"

    escrow_address = Chain.current_escrow_contract_address
    unless escrow_address.present?
      redirect_to admin_treasury_path, alert: "Escrow contract address not configured"
      return
    end

    bps = params[:commission_bps].to_i
    unless bps >= 0 && bps <= 2000
      redirect_to admin_treasury_path, alert: "Commission must be between 0 and 2000 bps (0–20%)"
      return
    end

    rpc_url = Chain.current_rpc_url
    keystore_password = Rails.application.credentials.dig(:oracle, :keystore_password) || ""

    cmd = [
      Starknet::Constants::STARKLI_PATH, "invoke",
      escrow_address,
      "set_commission_bps",
      bps.to_s,
      "--account", Starknet::Constants::ACCOUNT_PATH,
      "--rpc", rpc_url,
      "--watch"
    ]

    stdout, stderr, status = Open3.capture3(
      { "STARKNET_KEYSTORE_PASSWORD" => keystore_password },
      *cmd
    )

    unless status.success?
      Rails.logger.error("[Treasury#set_commission] Failed: #{stderr}")
      redirect_to admin_treasury_path, alert: "Failed to update commission — see server logs for details"
      return
    end

    tx_hash = stdout.strip.match(/0x[0-9a-f]+/i)&.to_s
    redirect_to admin_treasury_path, notice: "Commission updated to #{bps} bps (#{(bps / 100.0).round(2)}%). TX: #{tx_hash}"
  rescue StandardError => e
    Rails.logger.error("[Treasury#set_commission] #{e.class}: #{e.message}")
    redirect_to admin_treasury_path, alert: "Failed to update commission — see server logs"
  end

  content title: "Treasury" do
    escrow_address = Chain.current_escrow_contract_address
    oracle_address = Chain.current_oracle_wallet_address
    tokens = Token.where(chain: Chain.current).active.ordered

    balances = {}
    read_error = nil

    begin
      reader = Starknet::ContractReader.new
      tokens.each do |token|
        escrow_bal = begin
          reader.escrow_balance(token.contract_address)
        rescue StandardError => e
          Rails.logger.warn("[Treasury] #{token.code} escrow: #{e.message}")
          nil
        end
        oracle_bal = begin
          reader.oracle_wallet_balance(token.contract_address)
        rescue StandardError => e
          Rails.logger.warn("[Treasury] #{token.code} oracle: #{e.message}")
          nil
        end

        balances[token.id] = {
          escrow_wei: escrow_bal,
          oracle_wei: oracle_bal,
          escrow_human: escrow_bal ? (escrow_bal.to_d / BigDecimal(10)**token.decimals).round(6) : nil,
          oracle_human: oracle_bal ? (oracle_bal.to_d / BigDecimal(10)**token.decimals).round(6) : nil
        }
      end
      current_commission_bps = begin
        reader.commission_bps
      rescue StandardError => e
        Rails.logger.warn("[Treasury] commission_bps: #{e.message}")
        nil
      end
    rescue StandardError => e
      read_error = e.message
      current_commission_bps = nil
    end

    active_matches_scope  = Match.where(status: %w[waiting pending_deposits matched pending_verification])
    settled_matches_scope = Match.where(status: "settled")
    active_match_count  = active_matches_scope.count
    settled_match_count = settled_matches_scope.count
    active_match_ids    = active_matches_scope.pluck(:id)

    commission_by_token = {}
    tokens.each do |t|
      commission_wei = settled_matches_scope.where(token: t)
                                            .sum("CAST(wager_amount_wei AS numeric) * 2 * 350 / 10000")
      commission_by_token[t.id] = (commission_wei.to_d / BigDecimal(10)**t.decimals).round(6)
    end

    # Locked funds: match deposits (only actually deposited players)
    locked_matches_by_token = {}
    tokens.each do |t|
      deposited_wei = MatchPlayer.where(match_id: active_match_ids, deposited: true)
                                 .joins(:match).where(matches: { token_id: t.id })
                                 .sum("CAST(matches.wager_amount_wei AS numeric)")
      locked_matches_by_token[t.id] = (deposited_wei.to_d / BigDecimal(10)**t.decimals).round(6)
    end

    # Locked funds: tournament deposits (only actually deposited participants)
    active_tournaments_scope = Tournament.where(status: %w[registration locked in_progress])
    active_tournament_count  = active_tournaments_scope.count
    active_tournament_ids    = active_tournaments_scope.pluck(:id)

    locked_tournaments_by_token = {}
    tokens.each do |t|
      deposited_wei = TournamentParticipant.where(tournament_id: active_tournament_ids, deposited: true)
                                           .joins(:tournament).where(tournaments: { token_id: t.id })
                                           .sum("CAST(tournaments.entry_fee_wei AS numeric)")
      locked_tournaments_by_token[t.id] = (deposited_wei.to_d / BigDecimal(10)**t.decimals).round(6)
    end

    active_deposit_by_token = {}
    tokens.each do |t|
      total_wei = active_matches_scope.where(token: t).sum("CAST(wager_amount_wei AS numeric)")
      active_deposit_by_token[t.id] = (total_wei.to_d / BigDecimal(10)**t.decimals).round(4)
    end

    active_match_count_by_token   = active_matches_scope.group(:token_id).count
    active_deposit_count_by_token = MatchPlayer.where(match_id: active_match_ids, deposited: true)
                                               .joins(:match).group("matches.token_id").count

    recent_txs = OracleTransaction.order(created_at: :desc).limit(5).includes(:match)
    pending_txs = OracleTransaction.where(status: "pending").count
    failed_txs = OracleTransaction.where(status: "failed").count
    total_txs = OracleTransaction.count

    token_colors = {
      "STRK" => { border: "#8b5cf6", bg: "rgba(139,92,246,0.1)", text: "#7c3aed" },
      "ETH"  => { border: "#3b82f6", bg: "rgba(59,130,246,0.1)", text: "#2563eb" },
      "USDC" => { border: "#10b981", bg: "rgba(16,185,129,0.1)", text: "#059669" }
    }
    default_color = { border: "#6b7280", bg: "rgba(107,114,128,0.12)", text: "#9ca3af" }

    # Embedded styles — only way to beat ActiveAdmin's CSS specificity
    text_node raw(<<~HTML)
      <style>
        .tz-banner { background: rgba(139,92,246,0.06); border: 1px solid rgba(139,92,246,0.2); border-radius: 10px; padding: 16px 20px; margin-bottom: 20px; }
        .tz-banner-row { display: flex !important; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 12px; }
        .tz-banner-left { display: flex !important; align-items: center; gap: 16px; flex-wrap: wrap; }
        .tz-banner h2 { font-size: 20px; font-weight: 700; margin: 0; line-height: 1; }
        .tz-pill { display: inline-flex !important; align-items: center; gap: 6px; background: rgba(0,0,0,0.03); border: 1px solid rgba(0,0,0,0.1); border-radius: 6px; padding: 4px 10px; font-size: 12px; }
        .tz-pill-label { font-size: 9px; font-weight: 700; letter-spacing: 1px; text-transform: uppercase; opacity: 0.35; }
        .tz-pill-val { opacity: 0.65; font-family: ui-monospace, SFMono-Regular, monospace; }
        .tz-connected { display: inline-block; padding: 4px 12px; border-radius: 20px; font-size: 10px; font-weight: 700; letter-spacing: 1px; color: #fff; }

        .tz-tokens { display: grid !important; grid-template-columns: repeat(3, 1fr) !important; gap: 16px !important; margin-bottom: 20px !important; }
        @media (max-width: 900px) { .tz-tokens { grid-template-columns: 1fr !important; } }
        .tz-token { background: #fff; border: 1px solid rgba(0,0,0,0.1); border-radius: 10px; padding: 20px; }
        .tz-token-head { display: flex !important; align-items: center; gap: 10px; margin-bottom: 14px; }
        .tz-token-badge { display: inline-flex; align-items: center; padding: 3px 10px; border-radius: 6px; font-size: 12px; font-weight: 800; letter-spacing: 0.5px; }
        .tz-token-sym { font-size: 12px; opacity: 0.35; }
        .tz-token-total { font-size: 28px; font-weight: 700; font-variant-numeric: tabular-nums; line-height: 1.1; margin-bottom: 2px; }
        .tz-token-lbl { font-size: 11px; opacity: 0.35; margin-bottom: 12px; }
        .tz-bar { display: flex !important; height: 3px; border-radius: 2px; overflow: hidden; background: rgba(0,0,0,0.06); margin-bottom: 12px; }
        .tz-bar-fill { height: 100%; }
        .tz-token-rows { display: flex !important; flex-direction: column; gap: 4px; }
        .tz-token-r { display: flex !important; justify-content: space-between; align-items: center; }
        .tz-token-r-lbl { font-size: 11px; opacity: 0.4; }
        .tz-token-r-val { font-size: 13px; font-weight: 600; font-variant-numeric: tabular-nums; opacity: 0.75; }

        .tz-grid2 { display: grid !important; grid-template-columns: 1fr 1fr !important; gap: 20px !important; margin-bottom: 20px !important; }
        @media (max-width: 900px) { .tz-grid2 { grid-template-columns: 1fr !important; } }
        .tz-card { background: #fff; border: 1px solid rgba(0,0,0,0.1); border-radius: 10px; padding: 20px 24px; }
        .tz-title { font-size: 11px; font-weight: 700; opacity: 0.45; text-transform: uppercase; letter-spacing: 1px; margin-bottom: 16px; }

        .tz-activity { display: grid !important; grid-template-columns: 1fr 1px 1fr 1px 1fr !important; gap: 0 !important; }
        @media (max-width: 700px) { .tz-activity { grid-template-columns: 1fr !important; } .tz-divider { display: none; } }
        .tz-divider { background: rgba(0,0,0,0.08); margin: 0 20px; }
        .tz-col-lbl { font-size: 11px; font-weight: 700; opacity: 0.4; text-transform: uppercase; letter-spacing: 0.5px; margin-bottom: 6px; }
        .tz-big-num { font-size: 28px; font-weight: 700; font-variant-numeric: tabular-nums; line-height: 1.1; margin-bottom: 2px; }
        .tz-sub { font-size: 11px; opacity: 0.35; }
        .tz-arow { display: flex !important; justify-content: space-between; align-items: center; padding: 5px 0; }
        .tz-arow + .tz-arow { border-top: 1px solid rgba(0,0,0,0.06); }
        .tz-arow-code { font-size: 12px; font-weight: 700; opacity: 0.5; }
        .tz-arow-val { font-size: 12px; font-variant-numeric: tabular-nums; opacity: 0.75; }
        .tz-empty { font-size: 12px; opacity: 0.3; margin-top: 12px; font-style: italic; }

        .tz-oracle-head { display: flex !important; justify-content: space-between; align-items: flex-start; margin-bottom: 8px; }
        .tz-oracle-head .tz-title { margin-bottom: 0; }
        .tz-badges { display: flex !important; gap: 6px; flex-wrap: wrap; }
        .tz-badge { display: inline-block; padding: 3px 10px; border-radius: 20px; font-size: 11px; font-weight: 700; }
        .tz-txrow { display: flex !important; justify-content: space-between; align-items: center; padding: 8px 0; }
        .tz-txrow + .tz-txrow { border-top: 1px solid rgba(0,0,0,0.06); }
        .tz-txrow-left { display: flex !important; align-items: center; gap: 10px; }
        .tz-dot { width: 8px; height: 8px; border-radius: 50%; flex-shrink: 0; display: inline-block; }
        .tz-txrow-text { font-size: 12px; opacity: 0.7; }
        .tz-txrow-time { font-size: 11px; opacity: 0.4; }
        .tz-link { color: #7c3aed; text-decoration: none; font-size: 13px; font-weight: 600; }
        .tz-link:hover { color: #6d28d9; text-decoration: underline; }

        .tz-withdraw { margin-top: 20px; }
        .tz-w-dest { display: flex !important; align-items: center; margin-bottom: 16px; padding: 8px 12px; background: rgba(0,0,0,0.02); border: 1px solid rgba(0,0,0,0.06); border-radius: 6px; }
        .tz-w-fields-compact { display: grid !important; grid-template-columns: 200px 1fr auto !important; gap: 16px !important; align-items: end !important; margin-bottom: 14px !important; }
        @media (max-width: 900px) { .tz-w-fields-compact { grid-template-columns: 1fr 1fr !important; } }
        @media (max-width: 600px) { .tz-w-fields-compact { grid-template-columns: 1fr !important; } }
        .tz-f-label { display: block !important; font-size: 11px; font-weight: 600; margin-bottom: 6px; opacity: 0.45; text-transform: uppercase; letter-spacing: 0.5px; }
        .tz-f-input { width: 100% !important; padding: 10px 14px !important; border-radius: 8px !important; border: 1px solid rgba(0,0,0,0.15) !important; background: #fff !important; color: inherit !important; font-size: 14px !important; outline: none !important; box-sizing: border-box !important; transition: border-color 0.2s, box-shadow 0.2s; }
        .tz-f-input:focus { border-color: rgba(139,92,246,0.5) !important; box-shadow: 0 0 0 3px rgba(139,92,246,0.1) !important; }
        .tz-f-input::placeholder { opacity: 0.25; }
        select.tz-f-input { cursor: pointer; appearance: auto; }
        .tz-f-row { display: flex !important; gap: 8px; align-items: stretch; }
        .tz-f-row .tz-f-input { flex: 1; }
        .tz-btn-max { display: inline-flex !important; align-items: center !important; padding: 10px 16px !important; border-radius: 8px !important; border: 1px solid rgba(139,92,246,0.3) !important; background: rgba(139,92,246,0.1) !important; color: #a78bfa !important; font-size: 11px !important; font-weight: 700 !important; letter-spacing: 1px; text-decoration: none !important; cursor: pointer; white-space: nowrap; transition: all 0.2s; }
        .tz-btn-max:hover { background: rgba(139,92,246,0.2) !important; border-color: rgba(139,92,246,0.5) !important; color: #c4b5fd !important; }
        .tz-btn-send { display: inline-flex !important; align-items: center !important; justify-content: center !important; width: 100% !important; padding: 10px 24px !important; border-radius: 8px !important; border: none !important; background: linear-gradient(135deg, #7c3aed, #6d28d9) !important; color: #fff !important; font-size: 14px !important; font-weight: 600 !important; cursor: pointer; white-space: nowrap; transition: all 0.2s; }
        .tz-btn-send:hover { background: linear-gradient(135deg, #8b5cf6, #7c3aed) !important; box-shadow: 0 4px 20px rgba(124,58,237,0.3) !important; }
        .tz-warning { font-size: 12px; color: #fbbf24; opacity: 0.5; display: flex !important; align-items: center; gap: 6px; margin-top: 4px; }
        .tz-mono { font-family: ui-monospace, SFMono-Regular, monospace; }
      </style>
    HTML

    # ── Banner ──
    div class: "tz-banner" do
      div class: "tz-banner-row" do
        div class: "tz-banner-left" do
          h2 { text_node "Treasury" }
          [
            [ "Escrow", escrow_address ],
            [ "Oracle", oracle_address ]
          ].each do |lbl, addr|
            span class: "tz-pill" do
              span(class: "tz-pill-label") { text_node lbl }
              span(class: "tz-pill-val tz-mono") do
                text_node addr.present? ? "#{addr[0..9]}...#{addr[-6..]}" : "Not set"
              end
            end
          end
          span class: "tz-pill" do
            span(class: "tz-pill-label") { text_node "Pending TXs" }
            span(class: "tz-pill-val") { text_node pending_txs.to_s }
          end
        end
        if read_error
          span(class: "tz-connected", style: "background: #ef4444;") { text_node "RPC ERROR" }
        else
          span(class: "tz-connected", style: "background: #22c55e;") { text_node "CONNECTED" }
        end
      end
    end

    # ── Token Balance Cards ──
    div class: "tz-tokens" do
      tokens.each do |token|
        bal = balances[token.id]
        escrow_val = bal&.dig(:escrow_human)&.to_f || 0.0
        oracle_val = bal&.dig(:oracle_human)&.to_f || 0.0
        total_val = escrow_val.round(6)
        tc = token_colors[token.code] || default_color

        matches_locked = locked_matches_by_token[token.id]&.to_f || 0.0
        tournaments_locked = locked_tournaments_by_token[token.id]&.to_f || 0.0
        total_locked = (matches_locked + tournaments_locked).round(6)
        available = [ escrow_val - total_locked, 0.0 ].max.round(6)

        total_nonzero = escrow_val + oracle_val
        escrow_pct = total_nonzero > 0 ? ((escrow_val / total_nonzero) * 100).round(1) : 50
        oracle_pct = total_nonzero > 0 ? (100 - escrow_pct) : 50

        div class: "tz-token", style: "border-left: 3px solid #{tc[:border]};" do
          div class: "tz-token-head" do
            span(class: "tz-token-badge", style: "background: #{tc[:bg]}; color: #{tc[:text]};") { text_node token.code }
            span(class: "tz-token-sym") { text_node token.symbol }
          end
          div(class: "tz-token-total") { text_node total_val.to_s }
          div(class: "tz-token-lbl") { text_node "Total Balance" }
          div(class: "tz-bar", "aria-hidden": "true") do
            div(class: "tz-bar-fill", style: "width: #{escrow_pct}%; background: #{tc[:border]}; opacity: 0.7;") { }
            div(class: "tz-bar-fill", style: "width: #{oracle_pct}%; background: #{tc[:text]}; opacity: 0.4;") { }
          end
          div class: "tz-token-rows" do
            div class: "tz-token-r" do
              span(class: "tz-token-r-lbl") { text_node "Escrow" }
              span(class: "tz-token-r-val") { text_node escrow_val.to_s }
            end
            div class: "tz-token-r" do
              span(class: "tz-token-r-lbl", style: "padding-left: 10px;") { text_node "Matches" }
              span(class: "tz-token-r-val", style: "font-size: 11px; opacity: 0.5;") { text_node matches_locked.to_s }
            end
            div class: "tz-token-r" do
              span(class: "tz-token-r-lbl", style: "padding-left: 10px;") { text_node "Tournaments" }
              span(class: "tz-token-r-val", style: "font-size: 11px; opacity: 0.5;") { text_node tournaments_locked.to_s }
            end
            div class: "tz-token-r" do
              span(class: "tz-token-r-lbl", style: "padding-left: 10px;") do
                text_node "Available"
              end
              span(class: "tz-token-r-val", style: "color: #22c55e; font-size: 11px;") { text_node available.to_s }
            end
            div(class: "tz-token-r", style: "border-top: 1px solid rgba(0,0,0,0.06); margin-top: 4px; padding-top: 4px;") do
              span(class: "tz-token-r-lbl") { text_node "Oracle" }
              span(class: "tz-token-r-val") { text_node oracle_val.to_s }
            end
          end
        end
      end
    end

    # ── Platform Activity + Oracle Transactions ──
    div class: "tz-grid2" do
      div class: "tz-card" do
        div(class: "tz-title") { text_node "Platform Activity" }
        div class: "tz-activity" do
          # Left: Active Matches
          div do
            div(class: "tz-col-lbl") { text_node "Active Matches" }
            div(class: "tz-big-num") { text_node active_match_count.to_s }
            div(class: "tz-sub") { text_node "matches in play" }
            if active_match_ids.any?
              div style: "margin-top: 12px;" do
                tokens.each do |t|
                  mc = active_match_count_by_token[t.id].to_i
                  next if mc.zero?
                  dc = active_deposit_count_by_token[t.id].to_i
                  div class: "tz-arow" do
                    span(class: "tz-arow-code") { text_node t.code }
                    span(class: "tz-arow-val") { text_node "#{active_deposit_by_token[t.id]} — #{mc}m / #{dc}d" }
                  end
                end
              end
            else
              div(class: "tz-empty") { text_node "No active matches" }
            end
          end

          div(class: "tz-divider") { }

          # Middle: Active Tournaments
          div do
            div(class: "tz-col-lbl") { text_node "Active Tournaments" }
            div(class: "tz-big-num") { text_node active_tournament_count.to_s }
            div(class: "tz-sub") { text_node "tournaments running" }
            if active_tournament_ids.any?
              div style: "margin-top: 12px;" do
                tokens.each do |t|
                  locked = locked_tournaments_by_token[t.id]&.to_f || 0.0
                  next if locked.zero?
                  div class: "tz-arow" do
                    span(class: "tz-arow-code") { text_node t.code }
                    span(class: "tz-arow-val") { text_node locked.to_s }
                  end
                end
              end
            else
              div(class: "tz-empty") { text_node "No active tournaments" }
            end
          end

          div(class: "tz-divider") { }

          # Right: Commission
          div do
            commission_label = current_commission_bps ? "Commission (#{(current_commission_bps / 100.0).round(2)}%)" : "Commission"
            div(class: "tz-col-lbl") { text_node commission_label }
            div(class: "tz-big-num") { text_node settled_match_count.to_s }
            div(class: "tz-sub") { text_node "settled matches" }
            div style: "margin-top: 12px;" do
              tokens.each do |t|
                comm = commission_by_token[t.id]
                div class: "tz-arow" do
                  span(class: "tz-arow-code") { text_node t.code }
                  span(class: "tz-arow-val", style: comm.to_f > 0 ? "color: #22c55e;" : "") do
                    text_node comm.to_f > 0 ? "+#{comm}" : comm.to_s
                  end
                end
              end
            end
          end
        end
      end

      # Oracle Transactions
      div class: "tz-card" do
        div class: "tz-oracle-head" do
          div(class: "tz-title") { text_node "Oracle Transactions" }
          div class: "tz-badges" do
            span(class: "tz-badge", style: "background: rgba(217,119,6,0.15); color: #fbbf24;") { text_node "#{pending_txs} Pending" }
            span(class: "tz-badge", style: "background: rgba(220,38,38,0.15); color: #f87171;") { text_node "#{failed_txs} Failed" }
            span(class: "tz-badge", style: "background: rgba(255,255,255,0.06); color: rgba(255,255,255,0.5);") { text_node "#{total_txs} Total" }
          end
        end

        if recent_txs.any?
          recent_txs.each do |tx|
            div class: "tz-txrow" do
              div class: "tz-txrow-left" do
                color = case tx.status
                when "confirmed" then "#22c55e"
                when "failed" then "#ef4444"
                else "#d97706"
                end
                span(class: "tz-dot", style: "background: #{color};") { }
                span(class: "tz-txrow-text") { text_node "Match ##{tx.match_id} — #{tx.action}" }
              end
              span(class: "tz-txrow-time") { text_node time_ago_in_words(tx.created_at) + " ago" }
            end
          end
        else
          div(class: "tz-empty") { text_node "No transactions yet" }
        end

        div style: "text-align: center; margin-top: 14px;" do
          a(href: admin_oracle_transactions_path, class: "tz-link") { text_node "View All Transactions \u2192" }
        end
      end
    end

    # ── Bottom grid: Collect + Commission ──
    div class: "tz-grid2" do
      # ── Collect to Oracle ──
      div class: "tz-card" do
        div(class: "tz-title") { text_node "Collect to Oracle Wallet" }
        div class: "tz-w-dest" do
          span(style: "font-size: 12px; opacity: 0.4;") { text_node "Destination:" }
          span(class: "tz-mono", style: "font-size: 12px; opacity: 0.65; margin-left: 6px;") do
            text_node oracle_address.present? ? "#{oracle_address[0..9]}...#{oracle_address[-6..]}" : "Not set"
          end
        end

        form action: admin_treasury_withdraw_path, method: :post do
          input type: "hidden", name: "authenticity_token", value: form_authenticity_token

          div do
            label "Token", class: "tz-f-label", for: "withdraw_token"
            select name: "token_id", id: "withdraw_token", class: "tz-f-input", style: "margin-bottom: 12px;" do
              tokens.each do |token|
                bal = balances[token.id]
                escrow_val = bal&.dig(:escrow_human) || 0
                option "#{token.code} (#{escrow_val})", value: token.id, "data-balance": escrow_val
              end
            end
          end

          div do
            label "Amount", class: "tz-f-label", for: "withdraw_amount"
            div class: "tz-f-row", style: "margin-bottom: 14px;" do
              input name: "amount", id: "withdraw_amount", type: "text",
                    placeholder: "0.0", class: "tz-f-input"
              a "MAX", href: "#", class: "tz-btn-max", onclick: "fillMaxBalance(); return false;"
            end
          end

          input type: "submit", value: "Collect", class: "tz-btn-send"
        end

        text_node raw(<<~HTML)
          <script>
            function fillMaxBalance() {
              var sel = document.getElementById('withdraw_token');
              var opt = sel.options[sel.selectedIndex];
              document.getElementById('withdraw_amount').value = opt.dataset.balance || '0';
            }
          </script>
        HTML
      end

      # ── Commission Settings ──
      div class: "tz-card" do
        div(class: "tz-title") { text_node "Commission Settings" }

        current_pct = current_commission_bps ? (current_commission_bps / 100.0).round(2) : nil

        div style: "margin-bottom: 16px;" do
          div(class: "tz-col-lbl") { text_node "Current Rate (on-chain)" }
          if current_commission_bps
            div(class: "tz-big-num") { text_node "#{current_pct}%" }
            div(class: "tz-sub") { text_node "#{current_commission_bps} basis points" }
          else
            div(class: "tz-empty") { text_node "Could not read from contract" }
          end
        end

        form action: admin_treasury_set_commission_path, method: :post do
          input type: "hidden", name: "authenticity_token", value: form_authenticity_token

          div style: "margin-bottom: 12px;" do
            label "New Commission (%)", class: "tz-f-label", for: "commission_pct"
            div class: "tz-f-row" do
              input name: "commission_bps", id: "commission_pct", type: "number",
                    min: "0", max: "2000", step: "1",
                    value: current_commission_bps || 350,
                    class: "tz-f-input", style: "flex: 1;",
                    oninput: "updateBpsLabel(this.value)"
              span class: "tz-btn-max", style: "cursor: default; min-width: 60px; justify-content: center;", id: "bps_label" do
                text_node current_commission_bps ? "#{current_pct}%" : "3.5%"
              end
            end
          end

          div(class: "tz-sub", style: "margin-bottom: 14px;") { text_node "Enter basis points (100 = 1%, max 2000 = 20%). This calls set_commission_bps on the escrow contract." }

          input type: "submit", value: "Update Commission", class: "tz-btn-send",
                onclick: "return confirm('Update commission rate on-chain? This affects all future settlements.');"
        end

        text_node raw(<<~HTML)
          <script>
            function updateBpsLabel(bps) {
              var pct = (parseInt(bps) / 100).toFixed(2);
              document.getElementById('bps_label').textContent = pct + '%';
            }
          </script>
        HTML
      end
    end
  end
end
