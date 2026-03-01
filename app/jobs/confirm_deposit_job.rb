# frozen_string_literal: true

class ConfirmDepositJob < ApplicationJob
  queue_as :default
  retry_on StandardError, wait: :polynomially_longer, attempts: 10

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
        mp.update!(deposited: true)
        broadcast_lobby_prepend(match, mp)
        check_both_deposited(match)
        broadcast_update(match)
      else
        mp.update!(deposit_tx_hash: nil)
        broadcast_lobby_remove(match)
        broadcast_update(match)
        Rails.logger.error("Deposit tx #{tx_hash} reverted for match #{match_id}")
      end
    elsif finality == "REJECTED"
      mp.update!(deposit_tx_hash: nil)
      broadcast_lobby_remove(match)
      broadcast_update(match)
      Rails.logger.error("Deposit tx #{tx_hash} rejected for match #{match_id}")
    else
      # Still pending (RECEIVED or NOT_RECEIVED) — retry
      raise "Transaction #{tx_hash} not yet finalized (status: #{finality})"
    end
  end

  private

  def check_both_deposited(match)
    return unless match.pending_deposits? && match.both_deposited?

    match.confirm_funded!
    AutoVerifyMatchJob.set(wait: 5.minutes).perform_later(match.id)
  end

  def broadcast_lobby_prepend(match, mp)
    return unless mp.role == "creator" && match.waiting?

    match.broadcast_lobby_prepend
  end

  def broadcast_lobby_remove(match)
    match.broadcast_lobby_remove
  end

  def broadcast_update(match)
    match.broadcast_replace_to(
      "match_#{match.id}",
      target: "match_content",
      partial: "matches/match_content",
      locals: { match: match.reload }
    )
  end
end
