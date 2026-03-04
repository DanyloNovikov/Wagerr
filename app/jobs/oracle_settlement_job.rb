# frozen_string_literal: true

class OracleSettlementJob < ApplicationJob
  queue_as :default
  retry_on StandardError, wait: 10.seconds, attempts: 5
  retry_on Starknet::TransactionSender::TransactionError, wait: 30.seconds, attempts: 3

  def perform(match_id)
    match = Match.find(match_id)
    return unless match.verified?
    return unless match.winner
    return if OracleTransaction.where(match: match, action: "settle_winner").where(status: %w[pending confirmed]).exists?

    oracle_tx = OracleTransaction.create!(
      match: match,
      verification: match.verifications.order(created_at: :desc).first,
      action: "settle_winner",
      status: "pending",
      payload: { match_id: match.contract_match_id, winner: match.winner.starknet_address }
    )

    sender = Starknet::TransactionSender.new
    tx_hash = sender.settle_match(
      match_id: match.contract_match_id.to_i,
      winner_address: match.winner.starknet_address
    )

    oracle_tx.update!(status: "confirmed", tx_hash: tx_hash)
    match.update!(chain_tx_hash: tx_hash)
    match.settle!

    match.broadcast_replace_to(
      "match_#{match.id}",
      target: "match_content",
      partial: "matches/match_content",
      locals: { match: match.reload }
    )

    TournamentAdvancementJob.perform_later(match.id) if match.metadata&.dig("tournament_match_id")
  rescue Starknet::TransactionSender::TransactionError, ApiClients::StarknetRpc::RpcError => e
    oracle_tx&.update!(status: "failed", error_message: e.message)
    raise
  end
end
