# frozen_string_literal: true

class OracleRefundJob < ApplicationJob
  queue_as :default
  retry_on StandardError, wait: 10.seconds, attempts: 5

  def perform(match_id)
    match = Match.lock.find(match_id)
    return unless match.cancelled? || match.disputed?
    return if OracleTransaction.where(match: match, action: "refund").where(status: %w[pending confirmed]).exists?

    contract_id = Integer(match.contract_match_id.to_s, 10)
    raise "Invalid contract_match_id for match #{match.id}" unless contract_id.positive?

    deposited_count = match.match_players.where(deposited: true).count
    if deposited_count > 0 && match.token_contract_address.present?
      required = match.wager_amount_wei.to_i * deposited_count
      escrow_bal = Starknet::ContractReader.new.escrow_balance(match.token_contract_address)
      if escrow_bal < required
        raise "Escrow balance insufficient for refund on match #{match.id}: need #{required}, have #{escrow_bal}"
      end
    end

    oracle_tx = OracleTransaction.create!(
      match: match,
      action: "refund",
      status: "pending",
      payload: { match_id: match.contract_match_id }
    )

    player_addresses = match.match_players.includes(:user).where(deposited: true).map { |mp| mp.user.starknet_address }

    sender = Starknet::TransactionSender.new
    tx_hash = sender.refund_match(match_id: contract_id, player_addresses: player_addresses)

    oracle_tx.update!(status: "confirmed", tx_hash: tx_hash)
    match.settle! if match.may_settle?

    match.broadcast_match_content
  rescue Starknet::TransactionSender::TransactionError => e
    oracle_tx&.update!(status: "failed", error_message: e.message)
    raise
  end
end
