# frozen_string_literal: true

class ConfirmDepositJob < ApplicationJob
  queue_as :default

  class DepositVerificationError < StandardError; end
  class TransactionPendingError < StandardError; end

  retry_on TransactionPendingError, wait: 30.seconds, attempts: 10
  retry_on StandardError, wait: :polynomially_longer, attempts: 3
  discard_on DepositVerificationError

  def perform(match_id, user_id, tx_hash)
    match = Match.find(match_id)
    mp = match.match_players.find_by!(user_id: user_id)

    return if mp.deposited? # already confirmed

    client = ApiClients::StarknetRpc.new
    status = client.get_transaction_status(tx_hash)

    finality = status["finality_status"]
    execution = status["execution_status"]

    if finality == "ACCEPTED_ON_L2" || finality == "ACCEPTED_ON_L1"
      if execution == "SUCCEEDED"
        receipt = client.get_transaction_receipt(tx_hash)
        verify_deposit_event!(receipt, match, mp)
        mp.update!(deposited: true)
        broadcast_lobby_prepend(match, mp)
        check_both_deposited(match)
        match.broadcast_match_content
      else
        mp.update!(deposit_tx_hash: nil)
        broadcast_lobby_remove(match)
        match.broadcast_match_content
        Rails.logger.error("Deposit tx #{tx_hash} reverted for match #{match_id}")
      end
    elsif finality == "REJECTED"
      mp.update!(deposit_tx_hash: nil)
      broadcast_lobby_remove(match)
      match.broadcast_match_content
      Rails.logger.error("Deposit tx #{tx_hash} rejected for match #{match_id}")
    else
      # Still pending (RECEIVED or NOT_RECEIVED) — retry with dedicated error class
      raise TransactionPendingError, "Transaction #{tx_hash} not yet finalized (status: #{finality})"
    end
  end

  private

  def check_both_deposited(match)
    return unless match.pending_deposits? && match.both_deposited?

    advanced = false
    match.with_lock do
      match.reload
      if match.pending_deposits? && match.both_deposited?
        match.confirm_funded!
        advanced = true
      end
    end

    AutoVerifyMatchJob.set(wait: 5.minutes).perform_later(match.id) if advanced
  end

  def verify_deposit_event!(receipt, match, mp)
    escrow = Chain.current_escrow_contract_address&.downcase
    return if escrow.blank?

    events = receipt["events"] || []

    # Find a Deposit event from the escrow contract
    deposit_event = events.find { |e| e["from_address"]&.downcase == escrow }

    unless deposit_event
      Rails.logger.error("[ConfirmDeposit] Receipt for match #{match.id} has no events from escrow #{escrow}")
      raise DepositVerificationError, "Transaction did not interact with escrow contract"
    end

    # Verify event data matches expectations:
    # keys[0] = event selector, data contains match_id, depositor, amount
    event_data = deposit_event["data"] || []

    # Verify depositor address matches the player's wallet
    if event_data.length >= 2
      depositor = event_data[1]&.downcase&.sub(/\A0x0*/, "0x")
      expected_depositor = mp.user.starknet_address.downcase.sub(/\A0x0*/, "0x")
      unless depositor == expected_depositor
        Rails.logger.error("[ConfirmDeposit] Depositor mismatch for match #{match.id}: expected #{expected_depositor}, got #{depositor}")
        raise DepositVerificationError, "Deposit sender does not match player wallet"
      end
    end

    # Verify contract match_id if available
    if event_data.length >= 1 && match.contract_match_id.present?
      event_match_id = event_data[0].to_s.sub(/\A0x0*/, "0x")
      expected_match_id = "0x" + match.contract_match_id.to_i.to_s(16)
      unless event_match_id == expected_match_id
        Rails.logger.error("[ConfirmDeposit] Match ID mismatch in deposit event for match #{match.id}: expected #{expected_match_id}, got #{event_match_id}")
        raise DepositVerificationError, "Deposit event match_id does not match"
      end
    end

    # Verify token address matches the match's token (event field: token at index 2)
    if event_data.length >= 3 && match.token_contract_address.present?
      event_token = event_data[2].to_s.downcase.sub(/\A0x0*/, "0x")
      expected_token = match.token_contract_address.downcase.sub(/\A0x0*/, "0x")
      unless event_token == expected_token
        Rails.logger.error("[ConfirmDeposit] Token mismatch for match #{match.id}: expected #{expected_token}, got #{event_token}")
        raise DepositVerificationError, "Deposit token does not match expected token"
      end
    end

    # Verify deposit amount matches the wager (event field: amount as u256 low at index 3)
    if event_data.length >= 4 && match.wager_amount_wei.present?
      event_amount = event_data[3].to_s.to_i(16)
      expected_amount = match.wager_amount_wei.to_i
      unless event_amount == expected_amount
        Rails.logger.error("[ConfirmDeposit] Amount mismatch for match #{match.id}: expected #{expected_amount}, got #{event_amount}")
        raise DepositVerificationError, "Deposit amount does not match wager"
      end
    end
  end

  def broadcast_lobby_prepend(match, mp)
    return unless mp.role == "creator" && match.waiting?

    match.broadcast_lobby_prepend
  end

  def broadcast_lobby_remove(match)
    match.broadcast_lobby_remove
  end
end
