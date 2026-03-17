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
        verify_deposit_event!(receipt, match)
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

  def verify_deposit_event!(receipt, match)
    escrow = Chain.current_escrow_contract_address&.downcase
    return if escrow.blank?

    events = receipt["events"] || []
    has_escrow_event = events.any? { |e| e["from_address"]&.downcase == escrow }

    unless has_escrow_event
      Rails.logger.error("[ConfirmDeposit] Receipt for match #{match.id} has no events from escrow #{escrow}")
      raise DepositVerificationError, "Transaction did not interact with escrow contract"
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
