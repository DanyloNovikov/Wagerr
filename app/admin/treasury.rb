# frozen_string_literal: true

ActiveAdmin.register_page "Treasury" do
  menu priority: 2, label: "Treasury"

  page_action :withdraw, method: :post do
    token = Token.find(params[:token_id])
    recipient = params[:recipient_address]&.strip
    amount = params[:amount]&.strip

    if recipient.blank? || !recipient.match?(/\A0x[0-9a-fA-F]{1,64}\z/)
      redirect_to admin_treasury_path, alert: "Invalid recipient address"
      return
    end

    parsed_amount = begin
      parsed = BigDecimal(amount)
      raise ArgumentError if parsed <= 0
      parsed
    rescue ArgumentError, TypeError
      redirect_to admin_treasury_path, alert: "Invalid amount — must be a positive number"
      return
    end

    amount_wei = (parsed_amount * (10**token.decimals)).to_i.to_s

    transfer = Starknet::TokenTransfer.new
    tx_hash = transfer.transfer(
      token_address: token.contract_address,
      recipient: recipient,
      amount_wei: amount_wei
    )

    redirect_to admin_treasury_path, notice: "Withdrawal submitted! TX: #{tx_hash}"
  rescue => e
    redirect_to admin_treasury_path, alert: "Withdrawal failed: #{e.message}"
  end

  content title: "Treasury & Contract Balances" do
    escrow_address = Chain.current_escrow_contract_address
    oracle_address = Chain.current_oracle_wallet_address
    tokens = Token.active.ordered

    # Read on-chain balances
    balances = {}
    read_error = nil

    begin
      reader = Starknet::ContractReader.new
      tokens.each do |token|
        escrow_bal = begin; reader.escrow_balance(token.contract_address); rescue => e; Rails.logger.warn("[Treasury] #{token.code}: #{e.message}"); nil; end
        oracle_bal = begin; reader.oracle_wallet_balance(token.contract_address); rescue => e; Rails.logger.warn("[Treasury] #{token.code}: #{e.message}"); nil; end

        balances[token.id] = {
          escrow_wei: escrow_bal,
          oracle_wei: oracle_bal,
          escrow_human: escrow_bal ? (escrow_bal.to_f / (10**token.decimals)).round(6) : nil,
          oracle_human: oracle_bal ? (oracle_bal.to_f / (10**token.decimals)).round(6) : nil
        }
      end
    rescue => e
      read_error = e.message
    end

    # DB stats
    active_match_ids = Match.where(status: %w[waiting pending_deposits matched pending_verification]).pluck(:id)
    settled_match_ids = Match.where(status: "settled").pluck(:id)

    # --- Header ---
    div style: "background: linear-gradient(135deg, #064e3b 0%, #065f46 50%, #047857 100%); border-radius: 12px; padding: 24px; margin-bottom: 24px; color: #fff;" do
      div style: "display: flex; justify-content: space-between; align-items: center;" do
        div do
          div style: "font-size: 13px; text-transform: uppercase; letter-spacing: 1px; opacity: 0.7; margin-bottom: 4px;" do
            text_node "Treasury Management"
          end
          div style: "font-size: 24px; font-weight: 700;" do
            text_node "Contract & Wallet Balances"
          end
        end
        if escrow_address.present?
          div style: "text-align: right;" do
            div style: "font-size: 11px; opacity: 0.6; margin-bottom: 4px;" do
              text_node "ESCROW CONTRACT"
            end
            div style: "font-size: 13px; font-family: monospace; background: rgba(255,255,255,0.1); padding: 4px 10px; border-radius: 6px;" do
              text_node "#{escrow_address[0..9]}...#{escrow_address[-6..]}"
            end
          end
        end
      end
    end

    if read_error
      div style: "background: #fef2f2; border: 1px solid #fecaca; border-radius: 8px; padding: 16px; margin-bottom: 24px; color: #dc2626; font-size: 14px;" do
        text_node "Failed to read on-chain balances: #{read_error}"
      end
    end

    # --- Escrow Contract Balances ---
    div style: "margin-bottom: 24px;" do
      h3 style: "font-size: 16px; font-weight: 600; color: #374151; margin-bottom: 12px; display: flex; align-items: center; gap: 8px;" do
        span style: "font-size: 20px;" do
          text_node "\u{1F3E6}"
        end
        text_node "Escrow Contract Balances"
      end
      div style: "font-size: 12px; color: #6b7280; margin-bottom: 12px;" do
        text_node "Tokens currently held in the escrow smart contract (active deposits)"
      end

      div style: "display: grid; grid-template-columns: repeat(#{[ tokens.size, 3 ].min}, 1fr); gap: 16px;" do
        tokens.each do |token|
          bal = balances[token.id]
          div style: "background: #fff; border-radius: 10px; padding: 20px; border-left: 4px solid #10b981; box-shadow: 0 1px 3px rgba(0,0,0,0.08);" do
            div style: "display: flex; justify-content: space-between; align-items: flex-start;" do
              div do
                div style: "font-size: 12px; color: #6b7280; text-transform: uppercase; letter-spacing: 0.5px;" do
                  text_node token.code
                end
                if bal && bal[:escrow_human]
                  div style: "font-size: 28px; font-weight: 700; color: #111; margin-top: 4px;" do
                    text_node bal[:escrow_human].to_s
                  end
                else
                  div style: "font-size: 18px; color: #9ca3af; margin-top: 4px;" do
                    text_node "Unable to read"
                  end
                end
              end
              div style: "width: 44px; height: 44px; background: #ecfdf5; border-radius: 10px; display: flex; align-items: center; justify-content: center; font-size: 18px; font-weight: 700; color: #10b981;" do
                text_node token.symbol[0]
              end
            end
          end
        end
      end
    end

    # --- Oracle/Treasury Wallet Balances ---
    div style: "margin-bottom: 24px;" do
      h3 style: "font-size: 16px; font-weight: 600; color: #374151; margin-bottom: 12px; display: flex; align-items: center; gap: 8px;" do
        span style: "font-size: 20px;" do
          text_node "\u{1F4B0}"
        end
        text_node "Oracle / Treasury Wallet"
      end
      desc = "Balance of the oracle wallet"
      desc += " (#{oracle_address[0..9]}...#{oracle_address[-6..]})" if oracle_address.present?
      div style: "font-size: 12px; color: #6b7280; margin-bottom: 12px;" do
        text_node desc
      end

      div style: "display: grid; grid-template-columns: repeat(#{[ tokens.size, 3 ].min}, 1fr); gap: 16px;" do
        tokens.each do |token|
          bal = balances[token.id]
          div style: "background: #fff; border-radius: 10px; padding: 20px; border-left: 4px solid #3b82f6; box-shadow: 0 1px 3px rgba(0,0,0,0.08);" do
            div style: "display: flex; justify-content: space-between; align-items: flex-start;" do
              div do
                div style: "font-size: 12px; color: #6b7280; text-transform: uppercase; letter-spacing: 0.5px;" do
                  text_node token.code
                end
                if bal && bal[:oracle_human]
                  div style: "font-size: 28px; font-weight: 700; color: #111; margin-top: 4px;" do
                    text_node bal[:oracle_human].to_s
                  end
                else
                  div style: "font-size: 18px; color: #9ca3af; margin-top: 4px;" do
                    text_node "Unable to read"
                  end
                end
              end
              div style: "width: 44px; height: 44px; background: #eff6ff; border-radius: 10px; display: flex; align-items: center; justify-content: center; font-size: 18px; font-weight: 700; color: #3b82f6;" do
                text_node token.symbol[0]
              end
            end
          end
        end
      end
    end

    # --- DB Summary ---
    div style: "display: grid; grid-template-columns: 1fr 1fr; gap: 16px; margin-bottom: 24px;" do
      # Active deposits from DB
      div style: "background: #fff; border-radius: 10px; padding: 20px; box-shadow: 0 1px 3px rgba(0,0,0,0.08);" do
        h3 style: "font-size: 14px; font-weight: 600; color: #374151; margin-bottom: 12px; padding-bottom: 8px; border-bottom: 1px solid #e5e7eb;" do
          text_node "Active Deposits (DB)"
        end

        if active_match_ids.any?
          tokens.each do |token|
            active_for_token = Match.where(id: active_match_ids, token: token)
            total_wei = active_for_token.sum("CAST(wager_amount_wei AS numeric)")
            match_count = active_for_token.count
            deposited_players = MatchPlayer.where(match_id: active_match_ids, deposited: true)
                                           .joins(:match).where(matches: { token_id: token.id }).count

            next if match_count == 0

            div style: "display: flex; justify-content: space-between; align-items: center; padding: 8px 0; border-bottom: 1px solid #f3f4f6;" do
              div do
                span style: "font-weight: 600; color: #111;" do
                  text_node token.code
                end
                span style: "font-size: 12px; color: #6b7280; margin-left: 8px;" do
                  text_node "#{match_count} matches, #{deposited_players} deposits"
                end
              end
              div style: "font-weight: 600; color: #111;" do
                human = (total_wei.to_f / (10**token.decimals)).round(4)
                text_node "#{human} #{token.symbol} (wagers)"
              end
            end
          end
        else
          div style: "color: #9ca3af; text-align: center; padding: 16px;" do
            text_node "No active matches"
          end
        end
      end

      # Commission earned
      div style: "background: #fff; border-radius: 10px; padding: 20px; box-shadow: 0 1px 3px rgba(0,0,0,0.08);" do
        h3 style: "font-size: 14px; font-weight: 600; color: #374151; margin-bottom: 12px; padding-bottom: 8px; border-bottom: 1px solid #e5e7eb;" do
          text_node "Commission Earned (Settled Matches)"
        end

        if settled_match_ids.any?
          tokens.each do |token|
            settled_for_token = Match.where(id: settled_match_ids, token: token)
            total_pot_wei = settled_for_token.sum("CAST(wager_amount_wei AS numeric)") * 2
            commission_wei = (total_pot_wei * 350) / 10_000
            match_count = settled_for_token.count

            next if match_count == 0

            div style: "display: flex; justify-content: space-between; align-items: center; padding: 8px 0; border-bottom: 1px solid #f3f4f6;" do
              div do
                span style: "font-weight: 600; color: #111;" do
                  text_node token.code
                end
                span style: "font-size: 12px; color: #6b7280; margin-left: 8px;" do
                  text_node "#{match_count} settled"
                end
              end
              div style: "font-weight: 600; color: #059669;" do
                human = (commission_wei.to_f / (10**token.decimals)).round(6)
                text_node "+#{human} #{token.symbol}"
              end
            end
          end
        else
          div style: "color: #9ca3af; text-align: center; padding: 16px;" do
            text_node "No settled matches yet"
          end
        end
      end
    end

    # --- Withdrawal Form ---
    div style: "background: #fff; border-radius: 10px; padding: 24px; box-shadow: 0 1px 3px rgba(0,0,0,0.08); border-top: 3px solid #f59e0b;" do
      h3 style: "font-size: 16px; font-weight: 600; color: #374151; margin-bottom: 4px; display: flex; align-items: center; gap: 8px;" do
        span style: "font-size: 20px;" do
          text_node "\u{1F4E4}"
        end
        text_node "Withdraw from Oracle Wallet"
      end
      div style: "font-size: 12px; color: #6b7280; margin-bottom: 20px;" do
        text_node "Transfer tokens from the oracle/treasury wallet to another address. This sends an on-chain transaction."
      end

      form action: admin_treasury_withdraw_path, method: :post, style: "max-width: 600px;" do |f|
        input type: "hidden", name: "authenticity_token", value: form_authenticity_token

        # Token select
        div style: "margin-bottom: 16px;" do
          label "Token", style: "display: block; font-size: 13px; font-weight: 600; color: #374151; margin-bottom: 6px;"
          select name: "token_id", id: "withdraw_token", style: "width: 100%; padding: 10px 12px; border: 1px solid #d1d5db; border-radius: 8px; font-size: 14px; background: #fff;", onchange: "updateMaxBalance()" do
            tokens.each do |token|
              bal = balances[token.id]
              bal_val = bal && bal[:oracle_human] ? bal[:oracle_human] : 0
              bal_str = bal && bal[:oracle_human] ? " (#{bal[:oracle_human]} available)" : ""
              option "#{token.code}#{bal_str}", value: token.id, "data-balance": bal_val
            end
          end
        end

        # Recipient
        div style: "margin-bottom: 16px;" do
          label "Recipient Address", style: "display: block; font-size: 13px; font-weight: 600; color: #374151; margin-bottom: 6px;"
          input name: "recipient_address", type: "text", placeholder: "0x...", style: "width: 100%; padding: 10px 12px; border: 1px solid #d1d5db; border-radius: 8px; font-size: 14px; font-family: monospace;"
        end

        # Amount
        div style: "margin-bottom: 20px;" do
          label "Amount (human-readable, e.g. 1.5)", style: "display: block; font-size: 13px; font-weight: 600; color: #374151; margin-bottom: 6px;"
          div style: "display: flex; gap: 8px;" do
            input name: "amount", id: "withdraw_amount", type: "text", placeholder: "0.0", style: "flex: 1; padding: 10px 12px; border: 1px solid #d1d5db; border-radius: 8px; font-size: 14px;"
            button "Max", type: "button", onclick: "fillMaxBalance()", style: "padding: 10px 16px; background: #3b82f6; color: #fff; border: none; border-radius: 8px; font-size: 13px; font-weight: 600; cursor: pointer;"
          end
        end

        script do
          text_node raw("function fillMaxBalance() { var sel = document.getElementById('withdraw_token'); var opt = sel.options[sel.selectedIndex]; document.getElementById('withdraw_amount').value = opt.dataset.balance || '0'; } function updateMaxBalance() {}")
        end

        # Warning
        div style: "background: #fffbeb; border: 1px solid #fde68a; border-radius: 8px; padding: 12px; margin-bottom: 20px; font-size: 13px; color: #92400e;" do
          strong "Warning: "
          text_node "This will execute an on-chain transfer. Double-check the recipient address and amount before submitting."
        end

        input type: "submit", value: "Withdraw", style: "background: #f59e0b; color: #fff; border: none; padding: 12px 32px; border-radius: 8px; font-size: 14px; font-weight: 600; cursor: pointer;", onclick: "return confirm('Are you sure you want to withdraw? This action cannot be undone.');"
      end
    end
  end
end
