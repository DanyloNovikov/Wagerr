# frozen_string_literal: true

class OracleRefundJob < ApplicationJob
  queue_as :default
  retry_on StandardError, wait: 10.seconds, attempts: 5

  def perform(match_id)
    match = Match.find(match_id)
    return unless match.cancelled? || match.disputed?
    return if OracleTransaction.where(match: match, action: "refund").where(status: %w[pending confirmed]).exists?

    oracle_tx = OracleTransaction.create!(
      match: match,
      action: "refund",
      status: "pending",
      payload: { match_id: match.contract_match_id }
    )

    player_addresses = match.match_players.includes(:user).where(deposited: true).map { |mp| mp.user.starknet_address }

    sender = Starknet::TransactionSender.new
    tx_hash = sender.refund_match(match_id: match.contract_match_id.to_i, player_addresses: player_addresses)

    oracle_tx.update!(status: "confirmed", tx_hash: tx_hash)
    match.settle! if match.may_settle?

    match.broadcast_match_content
  rescue Starknet::TransactionSender::TransactionError => e
    oracle_tx&.update!(status: "failed", error_message: e.message)
    raise
  end
end
