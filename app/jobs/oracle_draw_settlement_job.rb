# frozen_string_literal: true

class OracleDrawSettlementJob < ApplicationJob
  queue_as :default
  retry_on Starknet::TransactionSender::TransactionError, wait: 30.seconds, attempts: 3
  retry_on StandardError, wait: 10.seconds, attempts: 5

  def perform(match_id)
    match = Match.lock.find(match_id)
    return unless match.disputed?
    return if OracleTransaction.where(match: match, action: "settle_draw").where(status: %w[pending confirmed]).exists?

    contract_id = Integer(match.contract_match_id.to_s, 10)
    raise "Invalid contract_match_id for match #{match.id}" unless contract_id.positive?

    player_addresses = match.match_players.includes(:user).where(deposited: true).map { |mp| mp.user.starknet_address }
    return if player_addresses.empty?

    if match.token_contract_address.present?
      pot = match.wager_amount_wei.to_i * player_addresses.size
      escrow_bal = Starknet::ContractReader.new.escrow_balance(match.token_contract_address)
      if escrow_bal < pot
        raise "Escrow balance insufficient for draw settlement on match #{match.id}: need #{pot}, have #{escrow_bal}"
      end
    end

    oracle_tx = OracleTransaction.create!(
      match: match,
      action: "settle_draw",
      status: "pending",
      payload: { match_id: match.contract_match_id, players: player_addresses }
    )

    sender = Starknet::TransactionSender.new
    tx_hash = sender.settle_draw_match(
      match_id: contract_id,
      player_addresses: player_addresses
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

    match.broadcast_match_content
  rescue Starknet::TransactionSender::TransactionError, ApiClients::StarknetRpc::RpcError => e
    oracle_tx&.update!(status: "failed", error_message: e.message)
    raise
  end
end
