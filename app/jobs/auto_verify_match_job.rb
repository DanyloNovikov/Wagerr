# frozen_string_literal: true

class AutoVerifyMatchJob < ApplicationJob
  queue_as :default
  retry_on Faraday::Error, wait: :polynomially_longer, attempts: 3

  def perform(match_id, attempt: 1)
    match = Match.find(match_id)
    return unless match.matched? || match.pending_verification?

    match.submit_result! if match.matched?

    verifier = build_verifier(match)
    result = verifier.verify

    case result[:status]
    when GameApi::BaseVerifier::STATUS_WINNER_FOUND
      handle_winner(match, result)
    when GameApi::BaseVerifier::STATUS_DRAW
      handle_draw(match, result)
    when GameApi::BaseVerifier::STATUS_NOT_FOUND
      handle_not_found(match, result, attempt)
    when GameApi::BaseVerifier::STATUS_ERROR
      handle_error(match, result, attempt)
    end

    broadcast_update(match)
  end

  private

  def build_verifier(match)
    provider_type = match.game.provider&.provider_type
    case provider_type
    when "chess_com"
      GameApi::ChessComVerifier.new(match)
    when "supercell"
      GameApi::SupercellVerifier.new(match)
    else
      raise "Unknown provider_type: #{provider_type}"
    end
  end

  def handle_winner(match, result)
    winner_name = result[:winner_name]
    mp = match.match_players.find { |p| p.in_game_name&.downcase == winner_name&.downcase }

    unless mp
      Rails.logger.warn("[AutoVerify] Winner '#{winner_name}' not found in match ##{match.id} players")
      create_verification(match, "rejected", result, "Winner name from API does not match any player")
      match.update!(dispute_reason: "API winner name mismatch")
      match.dispute!
      return
    end

    verification = create_verification(match, "confirmed", result)

    # Set winner
    mp.update!(result: "win")
    match.match_players.where.not(id: mp.id).update_all(result: "loss")

    verification.update!(winner_user_id: mp.user.id)
    match.update!(winner: mp.user)
    match.verify!

    # Stats & trust
    mp.user.increment!(:matches_won)
    match.players.where.not(id: mp.user.id).each { |loser| loser.increment!(:matches_lost) }
    Trust::ScoreCalculator.new(user: mp.user, event: :clean_match).call

    # Settle on-chain
    OracleSettlementJob.perform_later(match.id)

    Rails.logger.info("[AutoVerify] Match ##{match.id} winner: #{winner_name} (via #{result[:source]})")
  end

  def handle_draw(match, result)
    create_verification(match, "rejected", result, "Game ended in a draw")
    match.update!(dispute_reason: "Game ended in a draw — refund required")
    match.dispute!
    enqueue_refund(match)

    Rails.logger.info("[AutoVerify] Match ##{match.id} ended in draw (via #{result[:source]})")
  end

  def handle_not_found(match, result, attempt)
    max_attempts = 10
    if attempt < max_attempts
      # Retry in 3 minutes
      AutoVerifyMatchJob.set(wait: 3.minutes).perform_later(match.id, attempt: attempt + 1)
      Rails.logger.info("[AutoVerify] Match ##{match.id} game not found yet, retry #{attempt}/#{max_attempts}")
    else
      create_verification(match, "rejected", result, "Game not found after #{max_attempts} attempts")
      match.update!(dispute_reason: "Could not find game result via API after 30 minutes")
      match.dispute!
      enqueue_refund(match)
      Rails.logger.warn("[AutoVerify] Match ##{match.id} gave up after #{max_attempts} attempts")
    end
  end

  def handle_error(match, result, attempt)
    error_msg = result.dig(:details, :message) || "Unknown API error"
    Rails.logger.error("[AutoVerify] Match ##{match.id} API error: #{error_msg}")

    if attempt < 5
      AutoVerifyMatchJob.set(wait: 1.minute).perform_later(match.id, attempt: attempt + 1)
    else
      create_verification(match, "error", result, error_msg)
      match.update!(dispute_reason: "API verification failed: #{error_msg.truncate(200)}")
      match.dispute!
      enqueue_refund(match)
    end
  end

  def create_verification(match, status, result, error_message = nil)
    Verification.create!(
      match: match,
      status: status,
      winner_detected: result[:winner_name],
      confidence_score: result[:status] == GameApi::BaseVerifier::STATUS_WINNER_FOUND ? 100.0 : 0.0,
      raw_ai_response: result[:raw_response],
      source: result[:source] || "game_api",
      error_message: error_message,
      verified_at: Time.current
    )
  end

  def enqueue_refund(match)
    return unless match.match_players.where(deposited: true).exists?

    OracleRefundJob.perform_later(match.id)
  end

  def broadcast_update(match)
    match.reload
    match.broadcast_replace_to(
      "match_#{match.id}",
      target: "match_content",
      partial: "matches/match_content",
      locals: { match: match }
    )
  rescue => e
    Rails.logger.warn("[AutoVerify] Broadcast failed: #{e.message}")
  end
end
