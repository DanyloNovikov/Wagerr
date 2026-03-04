# frozen_string_literal: true

class OracleRefundJob < ApplicationJob
  queue_as :default
  retry_on StandardError, wait: 10.seconds, attempts: 5

  def perform(match_id)
    match = Match.find(match_id)
    return unless match.cancelled? || match.disputed?

    oracle_tx = OracleTransaction.create!(
      match: match,
      action: "refund",
      status: "pending",
      payload: { match_id: match.contract_match_id }
    )

    sender = Starknet::TransactionSender.new
    tx_hash = sender.refund_match(match_id: match.contract_match_id.to_i)

    oracle_tx.update!(status: "confirmed", tx_hash: tx_hash)

    match.broadcast_replace_to(
      "match_#{match.id}",
      target: "match_content",
      partial: "matches/match_content",
      locals: { match: match.reload }
    )
  rescue Starknet::TransactionSender::TransactionError => e
    oracle_tx&.update!(status: "failed", error_message: e.message)
    raise
  end
end
