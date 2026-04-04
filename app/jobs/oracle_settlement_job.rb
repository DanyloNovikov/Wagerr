# frozen_string_literal: true

class OracleSettlementJob < ApplicationJob
  queue_as :default
  retry_on Starknet::TransactionSender::TransactionError, wait: 30.seconds, attempts: 3
  retry_on StandardError, wait: 10.seconds, attempts: 5

  def perform(match_id)
    match = Match.lock.find(match_id)
    return unless match.verified?
    return unless match.winner
    return if OracleTransaction.where(match: match, action: "settle_winner").where(status: %w[pending confirmed]).exists?

    contract_id = Integer(match.contract_match_id.to_s, 10)
    raise "Invalid contract_match_id for match #{match.id}" unless contract_id.positive?

    # Verify escrow has sufficient funds before attempting settlement
    if match.token_contract_address.present?
      pot = match.wager_amount_wei.to_i * 2
      escrow_bal = Starknet::ContractReader.new.escrow_balance(match.token_contract_address)
      if escrow_bal < pot
        raise "Escrow balance insufficient for match #{match.id}: need #{pot}, have #{escrow_bal}"
      end
    end

    oracle_tx = OracleTransaction.create!(
      match: match,
      verification: match.verifications.order(created_at: :desc).first,
      action: "settle_winner",
      status: "pending",
      payload: { match_id: match.contract_match_id, winner: match.winner.starknet_address }
    )

    sender = Starknet::TransactionSender.new
    tx_hash = sender.settle_match(
      match_id: contract_id,
      winner_address: match.winner.starknet_address
    )

    oracle_tx.update!(status: "confirmed", tx_hash: tx_hash)
    match.update!(chain_tx_hash: tx_hash)
    match.settle!

    match.match_players.includes(:user).each do |mp|
      wager = match.wager_amount_wei.to_i
      mp.user.update_columns(
        total_wagered_wei: (mp.user.total_wagered_wei.to_i + wager).to_s
      )
    end

    if match.winner
      pot = match.wager_amount_wei.to_i * 2
      commission = (pot * match.commission_rate.to_f / 100).to_i
      winnings = pot - commission
      match.winner.update_columns(
        total_won_wei: (match.winner.total_won_wei.to_i + winnings).to_s
      )
    end

    match.broadcast_match_content

    TournamentAdvancementJob.perform_later(match.id) if match.metadata&.dig("tournament_match_id")
  rescue Starknet::TransactionSender::TransactionError, ApiClients::StarknetRpc::RpcError => e
    oracle_tx&.update!(status: "failed", error_message: e.message)
    raise
  end
end
